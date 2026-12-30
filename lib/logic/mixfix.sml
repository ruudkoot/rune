(* General mixfix parser (Danielsson-Norell precedence-layered Earley chart
   parser with ambiguity detection, ASCII/Unicode aliases, and DoS caps) and
   parenthesis-minimal Pretty.doc printer for Term.t and HoTerm.t
   (docs/plans/lib/logic.md, M3). *)

(* Implements: MIXFIX *)
structure Mixfix :> MIXFIX =
struct
  datatype print_mode =
      AsciiMode
    | UnicodeMode

  type print_options = {
    mode : print_mode,
    width : int,
    showTypes : bool
  }

  type span = SourcePos.span

  datatype parse_error =
      SyntaxError of {span : span, message : string}
    | AmbiguousParse of {span : span, readings : string list}
    | LimitExceeded of string

  datatype 'a parse_result =
      Parsed of 'a
    | ParseFailed of parse_error

  type parse_options = {
    maxInputBytes : int,
    maxTokens : int,
    maxChartItems : int,
    defaultSort : Signature.sort_id option,
    varEnv : (string * Signature.sort_id) list
  }

  type ho_parse_options = {
    maxInputBytes : int,
    maxTokens : int,
    maxChartItems : int,
    defaultTy : HoTerm.ty option,
    freeEnv : (string * HoTerm.ty) list,
    metaEnv : (string * HoTerm.ty) list
  }

  val defaultPrintOptions : print_options = {
    mode = AsciiMode,
    width = 80,
    showTypes = false
  }

  val defaultParseOptions : parse_options = {
    maxInputBytes = 65536,
    maxTokens = 8192,
    maxChartItems = 200000,
    defaultSort = NONE,
    varEnv = []
  }

  val defaultHoParseOptions : ho_parse_options = {
    maxInputBytes = 65536,
    maxTokens = 8192,
    maxChartItems = 200000,
    defaultTy = NONE,
    freeEnv = [],
    metaEnv = []
  }

  (* Unicode constants built strictly from 7-bit ASCII via Utf8.encode *)
  val utf8Lambda : string = Utf8.encode 0x03BB
  val utf8Arrow : string = Utf8.encode 0x2192

  val maxAmbiguousReadings : int = 4
  val maxBackpointersPerItem : int = 16

  fun cmpTriple ((s1 : int, p1 : int, d1 : int), (s2 : int, p2 : int, d2 : int)) : order =
    case Int.compare (s1, s2) of
      EQUAL =>
        (case Int.compare (p1, p2) of
           EQUAL => Int.compare (d1, d2)
         | ord => ord)
    | ord => ord

  structure TripleMap = OrdMapFn (struct type ord_key = int * int * int val compare = cmpTriple end)

  (* ---- Small Helpers & Error Formatting ---- *)

  fun formatError (err : parse_error) : string =
    case err of
      SyntaxError {span, message} =>
        "syntax error at " ^ SourcePos.formatSpan span ^ ": " ^ message
    | AmbiguousParse {span, readings} =>
        "ambiguous parse at " ^ SourcePos.formatSpan span ^ " (" ^ Int.toString (List.length readings)
        ^ " readings): " ^ String.concatWith " | " readings
    | LimitExceeded msg =>
        "limit exceeded: " ^ msg

  val emptySpan : span = SourcePos.emptySpan

  val mergeSpan : span * span -> span = SourcePos.spanBetween

  fun isAsciiIdentStart (c : char) : bool =
    Ascii.isAlpha c orelse c = #"_"

  fun isAsciiIdentChar (c : char) : bool =
    Ascii.isAlphaNum c orelse c = #"_"

  fun isPureIdent (s : string) : bool =
    let
      val n = String.size s
      fun allChars i =
        if i >= n then true
        else isAsciiIdentChar (String.sub (s, i)) andalso allChars (i + 1)
    in
      n > 0 andalso isAsciiIdentStart (String.sub (s, 0)) andalso allChars 1
    end

  fun endsWithIdentChar (s : string) : bool =
    let
      val n = String.size s
    in
      n > 0 andalso isAsciiIdentChar (String.sub (s, n - 1))
    end

  fun hasNonIdentChar (s : string) : bool =
    let
      val n = String.size s
      fun scan i =
        if i >= n then false
        else if not (isAsciiIdentChar (String.sub (s, i))) then true
        else scan (i + 1)
    in
      scan 0
    end

  fun startsWithIdentChar (s : string) : bool =
    String.size s > 0 andalso isAsciiIdentChar (String.sub (s, 0))

  fun hasSort (sig0 : Signature.t, sid : Signature.sort_id) : bool =
    (ignore (Signature.sortName (sig0, sid)); true)
    handle Signature.LogicError _ => false

  fun hasValidTy (fo : Signature.t, ty : HoTerm.ty) : bool =
    let
      val nodes : int ref = ref 0
      fun go (d : int, t0 : HoTerm.ty) : bool =
        let
          val n = !nodes + 1
        in
          if n > Term.maxTermNodes orelse d > Term.maxTermDepth then false
          else
            (nodes := n;
             case t0 of
               HoTerm.Base sid => hasSort (fo, sid)
             | HoTerm.Arrow (a, b) => go (d + 1, a) andalso go (d + 1, b))
        end
    in
      go (0, ty)
    end

  (* ---- Mixfix Pattern Classification ---- *)

  datatype mixfix_class =
      ClassClosed
    | ClassPrefix
    | ClassPostfix
    | ClassInfix

  fun classifyParts (parts : Signature.mixfix_part list) : mixfix_class =
    let
      fun lastPart [x] = x
        | lastPart (_ :: xs) = lastPart xs
        | lastPart [] = Signature.Token ""
    in
      case parts of
        [] => ClassClosed
      | first :: _ =>
          (case (first, lastPart parts) of
             (Signature.Token _, Signature.Token _) => ClassClosed
           | (Signature.Token _, Signature.Hole) => ClassPrefix
           | (Signature.Hole, Signature.Token _) => ClassPostfix
           | (Signature.Hole, Signature.Hole) => ClassInfix)
    end

  fun countHoles (parts : Signature.mixfix_part list) : int =
    List.foldl (fn (Signature.Hole, n) => n + 1 | (Signature.Token _, n) => n) 0 parts

  datatype annotated_part =
      APHole
    | APTok of string * string option

  fun annotateParts (syn : Signature.syntax_spec) : annotated_part list =
    let
      fun go ([], _, revAcc) = List.rev revAcc
        | go (Signature.Hole :: rest, utoks, revAcc) =
            go (rest, utoks, APHole :: revAcc)
        | go (Signature.Token s :: rest, u :: uRest, revAcc) =
            go (rest, uRest, APTok (s, SOME u) :: revAcc)
        | go (Signature.Token s :: rest, [], revAcc) =
            go (rest, [], APTok (s, NONE) :: revAcc)
    in
      go (#parts syn, Option.getOpt (#unicodeTokens syn, []), [])
    end

  fun tokenMatches (s : string, uOpt : string option) : string list =
    case uOpt of
      NONE => [s]
    | SOME u => if u = s then [s] else [s, u]

  (* ---- Tokenizer (Longest-Match ASCII + Unicode Aliases + 1-Based Spans) ---- *)

  datatype tok_kind =
      TokText of string
    | TokMeta of string

  type tok = {
    kind : tok_kind,
    text : string,
    span : span
  }

  fun insertDescLen (tok : string, lst : string list) : string list =
    case lst of
      [] => [tok]
    | x :: xs =>
        if tok = x then lst
        else if String.size tok > String.size x then tok :: lst
        else if String.size tok = String.size x andalso tok < x then tok :: lst
        else x :: insertDescLen (tok, xs)

  fun buildTokenTable (toks : string list) : string list vector =
    let
      val buckets : string list array = Array.array (256, [] : string list)
      fun addTok (t : string) : unit =
        if String.size t = 0 then ()
        else
          let
            val b = Char.ord (String.sub (t, 0))
            val cur = Array.sub (buckets, b)
          in
            Array.update (buckets, b, insertDescLen (t, cur))
          end
      val () = List.app addTok toks
    in
      Array.vector buckets
    end

  fun matchAt (input : string, pos : int, pat : string) : bool =
    let
      val inLen = String.size input
      val patLen = String.size pat
      fun eq i =
        if i >= patLen then true
        else String.sub (input, pos + i) = String.sub (pat, i) andalso eq (i + 1)
    in
      pos + patLen <= inLen andalso eq 0
    end

  fun tokenize
        {maxInputBytes : int,
         maxTokens : int,
         allowMeta : bool,
         declaredTokens : string list}
        (input : string) : tok vector parse_result =
    let
      val inLen = String.size input
    in
      if inLen > maxInputBytes then
        ParseFailed (LimitExceeded "input exceeds maxInputBytes")
      else
        let
          val lt = LineTable.build input
          val table = buildTokenTable declaredTokens

          fun findDeclared (pos : int, candidates : string list) : string option =
            case candidates of
              [] => NONE
            | pat :: rest =>
                if matchAt (input, pos, pat) then
                  let
                    val nextPos = pos + String.size pat
                    val okBoundary =
                      if endsWithIdentChar pat then
                        nextPos >= inLen
                        orelse not (isAsciiIdentChar (String.sub (input, nextPos)))
                      else true
                  in
                    if okBoundary then SOME pat
                    else findDeclared (pos, rest)
                  end
                else
                  findDeclared (pos, rest)

          fun scanIdentEnd (p : int) : int =
            if p < inLen andalso isAsciiIdentChar (String.sub (input, p)) then
              scanIdentEnd (p + 1)
            else p

          fun scanDigitsEnd (p : int) : int =
            if p < inLen andalso Char.isDigit (String.sub (input, p)) then
              scanDigitsEnd (p + 1)
            else p

          fun skipWs (p : int) : int =
            if p >= inLen then p
            else
              case String.sub (input, p) of
                #" " => skipWs (p + 1)
              | #"\t" => skipWs (p + 1)
              | #"\r" => skipWs (p + 1)
              | #"\n" => skipWs (p + 1)
              | _ => p

          fun loop (p0 : int, count : int, revAcc : tok list)
                : tok vector parse_result =
            let
              val p = skipWs p0
            in
              if p >= inLen then
                Parsed (Vector.fromList (List.rev revAcc))
              else if count >= maxTokens then
                ParseFailed (LimitExceeded "token count exceeds maxTokens")
              else
                let
                  val ch = String.sub (input, p)
                  val bucket = Vector.sub (table, Char.ord ch)
                  val declOpt = findDeclared (p, bucket)
                  val metaHandled =
                    if allowMeta andalso ch = #"?"
                       andalso p + 1 < inLen
                       andalso isAsciiIdentStart (String.sub (input, p + 1))
                    then
                      case declOpt of
                        SOME d => String.size d < 2
                      | NONE => true
                    else false
                in
                  if metaHandled then
                    let
                      val stop = scanIdentEnd (p + 1)
                      val name = String.substring (input, p + 1, stop - (p + 1))
                      val fullText = String.substring (input, p, stop - p)
                      val sp = LineTable.spanOf (lt, NONE, p, stop)
                      val tk : tok = {kind = TokMeta name, text = fullText, span = sp}
                    in
                      loop (stop, count + 1, tk :: revAcc)
                    end
                  else
                    case declOpt of
                      SOME pat =>
                        let
                          val stop = p + String.size pat
                          val sp = LineTable.spanOf (lt, NONE, p, stop)
                          val tk : tok = {kind = TokText pat, text = pat, span = sp}
                        in
                          loop (stop, count + 1, tk :: revAcc)
                        end
                    | NONE =>
                        if isAsciiIdentStart ch then
                          let
                            val stop = scanIdentEnd (p + 1)
                            val word = String.substring (input, p, stop - p)
                            val sp = LineTable.spanOf (lt, NONE, p, stop)
                            val tk : tok = {kind = TokText word, text = word, span = sp}
                          in
                            loop (stop, count + 1, tk :: revAcc)
                          end
                        else if Char.isDigit ch then
                          let
                            val stop = scanDigitsEnd (p + 1)
                            val num = String.substring (input, p, stop - p)
                            val sp = LineTable.spanOf (lt, NONE, p, stop)
                            val tk : tok = {kind = TokText num, text = num, span = sp}
                          in
                            loop (stop, count + 1, tk :: revAcc)
                          end
                        else
                          let
                            val (_, step) = Utf8.next (input, p)
                            val bad = String.substring (input, p, step)
                            val sp = LineTable.spanOf (lt, NONE, p, p + step)
                          in
                            ParseFailed
                              (SyntaxError
                                 {span = sp,
                                  message = "unexpected character \"" ^ bad ^ "\""})
                          end
                end
            end
        in
          loop (0, 0, [])
        end
    end

  (* ---- Raw Untyped ASTs & Equality (for Ambiguity Deduplication) ---- *)

  datatype raw_fo =
      RFoVar of string * span
    | RFoApp of Signature.symbol_id * raw_fo list * span

  datatype raw_ho =
      RHoIdent of string * span
    | RHoMeta of string * span
    | RHoConst of HoTerm.ho_sym_id * span
    | RHoApp of raw_ho * raw_ho * span
    | RHoLam of string * HoTerm.ty option * raw_ho * span

  fun rawFoSpan (RFoVar (_, sp)) = sp
    | rawFoSpan (RFoApp (_, _, sp)) = sp

  fun rawHoSpan (RHoIdent (_, sp)) = sp
    | rawHoSpan (RHoMeta (_, sp)) = sp
    | rawHoSpan (RHoConst (_, sp)) = sp
    | rawHoSpan (RHoApp (_, _, sp)) = sp
    | rawHoSpan (RHoLam (_, _, _, sp)) = sp

  fun eqRawFoList ([], []) = true
    | eqRawFoList (x :: xs, y :: ys) = eqRawFo (x, y) andalso eqRawFoList (xs, ys)
    | eqRawFoList _ = false

  and eqRawFo (RFoVar (a, _), RFoVar (b, _)) = a = b
    | eqRawFo (RFoApp (f1, args1, _), RFoApp (f2, args2, _)) =
        f1 = f2 andalso eqRawFoList (args1, args2)
    | eqRawFo _ = false

  fun eqRawHo (RHoIdent (a, _), RHoIdent (b, _)) = a = b
    | eqRawHo (RHoMeta (a, _), RHoMeta (b, _)) = a = b
    | eqRawHo (RHoConst (a, _), RHoConst (b, _)) = a = b
    | eqRawHo (RHoApp (f1, a1, _), RHoApp (f2, a2, _)) =
        eqRawHo (f1, f2) andalso eqRawHo (a1, a2)
    | eqRawHo (RHoLam (n1, t1, b1, _), RHoLam (n2, t2, b2, _)) =
        n1 = n2 andalso t1 = t2 andalso eqRawHo (b1, b2)
    | eqRawHo _ = false

  fun eqRawHoList ([], []) = true
    | eqRawHoList (x :: xs, y :: ys) = eqRawHo (x, y) andalso eqRawHoList (xs, ys)
    | eqRawHoList _ = false

  datatype raw_val =
      RVFo of raw_fo
    | RVFoList of raw_fo list
    | RVHo of raw_ho
    | RVHoList of raw_ho list
    | RVTy of HoTerm.ty
    | RVIdents of (string * span) list
    | RVParams of (string * HoTerm.ty option * span) list
    | RVTok of tok

  fun eqIdents ([], []) = true
    | eqIdents ((a, _) :: xs, (b, _) :: ys) = a = b andalso eqIdents (xs, ys)
    | eqIdents _ = false

  fun eqParams ([], []) = true
    | eqParams ((a, ta, _) :: xs, (b, tb, _) :: ys) =
        a = b andalso ta = tb andalso eqParams (xs, ys)
    | eqParams _ = false

  fun eqRawVal (RVFo a, RVFo b) = eqRawFo (a, b)
    | eqRawVal (RVFoList a, RVFoList b) = eqRawFoList (a, b)
    | eqRawVal (RVHo a, RVHo b) = eqRawHo (a, b)
    | eqRawVal (RVHoList a, RVHoList b) = eqRawHoList (a, b)
    | eqRawVal (RVTy a, RVTy b) = a = b
    | eqRawVal (RVIdents a, RVIdents b) = eqIdents (a, b)
    | eqRawVal (RVParams a, RVParams b) = eqParams (a, b)
    | eqRawVal (RVTok a, RVTok b) = #kind a = #kind b
    | eqRawVal _ = false

  fun eqRawValList ([], []) = true
    | eqRawValList (x :: xs, y :: ys) = eqRawVal (x, y) andalso eqRawValList (xs, ys)
    | eqRawValList _ = false

  fun addDistinct (eq : 'a * 'a -> bool) (cap : int) (x : 'a, xs : 'a list) : 'a list =
    if List.length xs >= cap then xs
    else if List.exists (fn y => eq (x, y)) xs then xs
    else x :: xs

  (* ---- Bounded Earley Chart Parser with SPPF Extraction ---- *)

  datatype gsym =
      NT of int
    | TermPred of (tok -> bool)

  type gprod = {
    lhs : int,
    rhs : gsym vector,
    action : raw_val list * span -> raw_val
  }

  datatype backptr =
      BpStart
    | BpScan of int * int       (* prevItemId, tokIdx *)
    | BpComplete of int * int   (* prevItemId, childItemId *)

  fun eqBackptr (BpStart, BpStart) = true
    | eqBackptr (BpScan (a1, b1), BpScan (a2, b2)) = a1 = a2 andalso b1 = b2
    | eqBackptr (BpComplete (a1, b1), BpComplete (a2, b2)) = a1 = a2 andalso b1 = b2
    | eqBackptr _ = false

  exception ChartLimitExceeded

  datatype earley_outcome =
      EarleyOk of raw_val list * int
    | EarleySyntaxError of span * string
    | EarleyLimit of string

  fun runEarley
        {numNT : int,
         startNT : int,
         prods : gprod vector,
         maxChartItems : int,
         tokens : tok vector} : earley_outcome =
    let
      val n = Vector.length tokens
    in
      if n = 0 then
        EarleySyntaxError (emptySpan, "unexpected end of input")
      else if maxChartItems <= 0 then
        EarleyLimit "Earley chart exceeded maxChartItems"
      else
        let
          (* Index productions by LHS nonterminal *)
          val lhsBuckets : int list array = Array.array (numNT, [] : int list)
          val numProds = Vector.length prods
          fun indexProds i =
            if i >= numProds then ()
            else
              let
                val l = #lhs (Vector.sub (prods, i))
              in
                Array.update (lhsBuckets, l, i :: Array.sub (lhsBuckets, l));
                indexProds (i + 1)
              end
          val () = indexProds 0
          val prodsByLhs : int list vector =
            Vector.tabulate (numNT, fn i => List.rev (Array.sub (lhsBuckets, i)))

          (* Growable item table *)
          val initCap = Int.min (maxChartItems, 256)
          val initCap' = if initCap < 16 then 16 else initCap
          val capRef : int ref = ref initCap'
          val itemCount : int ref = ref 0
          val edgeCount : int ref = ref 0
          val itemProd : int array ref = ref (Array.array (initCap', 0))
          val itemDot : int array ref = ref (Array.array (initCap', 0))
          val itemStart : int array ref = ref (Array.array (initCap', 0))
          val itemEnd : int array ref = ref (Array.array (initCap', 0))
          val itemBps : backptr list array ref =
            ref (Array.array (initCap', [] : backptr list))

          fun grow () : unit =
            let
              val oldCap = !capRef
              val doubled = oldCap * 2
              val newCap = if doubled > maxChartItems then maxChartItems else doubled
              val newCap' = if newCap <= oldCap then oldCap + 1 else newCap
              val oldP = !itemProd
              val oldD = !itemDot
              val oldS = !itemStart
              val oldE = !itemEnd
              val oldB = !itemBps
              val newP = Array.array (newCap', 0)
              val newD = Array.array (newCap', 0)
              val newS = Array.array (newCap', 0)
              val newE = Array.array (newCap', 0)
              val newB : backptr list array = Array.array (newCap', [] : backptr list)
              fun copy i =
                if i >= oldCap then ()
                else
                  (Array.update (newP, i, Array.sub (oldP, i));
                   Array.update (newD, i, Array.sub (oldD, i));
                   Array.update (newS, i, Array.sub (oldS, i));
                   Array.update (newE, i, Array.sub (oldE, i));
                   Array.update (newB, i, Array.sub (oldB, i));
                   copy (i + 1))
            in
              copy 0;
              capRef := newCap';
              itemProd := newP;
              itemDot := newD;
              itemStart := newS;
              itemEnd := newE;
              itemBps := newB
            end

          val colMaps : int TripleMap.map array =
            Array.array (n + 1, TripleMap.empty : int TripleMap.map)
          val waiting : int list IntMap.map array =
            Array.array (n + 1, IntMap.empty : int list IntMap.map)
          val colLists : int list array = Array.array (n + 1, [] : int list)

          (* Current column queue represented as reversed pending list *)
          val curQueue : int list ref = ref ([] : int list)

          fun addItem (col : int, curCol : int, pId : int, dot : int, start : int, bp : backptr)
                : unit =
            let
              val key = (start, pId, dot)
              val cmap = Array.sub (colMaps, col)
            in
              case TripleMap.find (cmap, key) of
                SOME existingId =>
                  let
                    val bps = Array.sub (!itemBps, existingId)
                  in
                    if List.length bps < maxBackpointersPerItem
                       andalso not (List.exists (fn b => eqBackptr (b, bp)) bps)
                    then
                      let
                        val total = !itemCount + !edgeCount + 1
                      in
                        if total > maxChartItems then raise ChartLimitExceeded
                        else
                          (edgeCount := !edgeCount + 1;
                           Array.update (!itemBps, existingId, bp :: bps))
                      end
                    else ()
                  end
              | NONE =>
                  let
                    val id = !itemCount
                    val total = id + !edgeCount + 1
                    val () =
                      if total > maxChartItems then raise ChartLimitExceeded
                      else ()
                    val () =
                      if id >= !capRef then grow () else ()
                    val () = itemCount := id + 1
                    val () = Array.update (!itemProd, id, pId)
                    val () = Array.update (!itemDot, id, dot)
                    val () = Array.update (!itemStart, id, start)
                    val () = Array.update (!itemEnd, id, col)
                    val () = Array.update (!itemBps, id, [bp])
                    val () = Array.update (colMaps, col, TripleMap.insert (cmap, key, id))
                    val () = Array.update (colLists, col, id :: Array.sub (colLists, col))
                    val prod = Vector.sub (prods, pId)
                    val () =
                      if dot < Vector.length (#rhs prod) then
                        (case Vector.sub (#rhs prod, dot) of
                           NT ntB =>
                             let
                               val wmap = Array.sub (waiting, col)
                               val prev = Option.getOpt (IntMap.find (wmap, ntB), [])
                             in
                               Array.update (waiting, col, IntMap.insert (wmap, ntB, id :: prev))
                             end
                         | TermPred _ => ())
                      else ()
                  in
                    if col = curCol then
                      curQueue := id :: !curQueue
                    else ()
                  end
            end

          fun processCol (col : int) : unit =
            let
              val predicted : bool array = Array.array (numNT, false)
              val () =
                if col = 0 then
                  (Array.update (predicted, startNT, true);
                   List.app
                     (fn pId => addItem (0, 0, pId, 0, 0, BpStart))
                     (Vector.sub (prodsByLhs, startNT)))
                else
                  curQueue := List.rev (Array.sub (colLists, col))

              fun drain () : unit =
                case !curQueue of
                  [] => ()
                | id :: rest =>
                    let
                      val () = curQueue := rest
                      val pId = Array.sub (!itemProd, id)
                      val dot = Array.sub (!itemDot, id)
                      val start = Array.sub (!itemStart, id)
                      val prod = Vector.sub (prods, pId)
                      val rhs = #rhs prod
                      val rhsLen = Vector.length rhs
                    in
                      if dot = rhsLen then
                        let
                          val lhs = #lhs prod
                          val wlist =
                            Option.getOpt (IntMap.find (Array.sub (waiting, start), lhs), [])
                        in
                          List.app
                            (fn wId =>
                               addItem
                                 (col, col,
                                  Array.sub (!itemProd, wId),
                                  Array.sub (!itemDot, wId) + 1,
                                  Array.sub (!itemStart, wId),
                                  BpComplete (wId, id)))
                            wlist;
                          drain ()
                        end
                      else
                        (case Vector.sub (rhs, dot) of
                           NT ntB =>
                             (if not (Array.sub (predicted, ntB)) then
                                (Array.update (predicted, ntB, true);
                                 List.app
                                   (fn cpId => addItem (col, col, cpId, 0, col, BpStart))
                                   (Vector.sub (prodsByLhs, ntB)))
                              else ();
                              drain ())
                         | TermPred pred =>
                             (if col < n andalso pred (Vector.sub (tokens, col)) then
                                addItem (col + 1, col, pId, dot + 1, start, BpScan (id, col))
                              else ();
                              drain ()))
                    end
            in
              drain ()
            end

          fun runCols (col : int) : int =
            if col > n then n
            else if col > 0 andalso List.null (Array.sub (colLists, col)) then col - 1
            else (processCol col; runCols (col + 1))

          val furthest = runCols 0
        in
          if furthest < n then
            let
              val badTok = Vector.sub (tokens, furthest)
            in
              EarleySyntaxError
                (#span badTok, "unexpected token \"" ^ #text badTok ^ "\"")
            end
          else
            let
              (* Find completed start items in column n *)
              val startCompleted =
                List.filter
                  (fn id =>
                     let
                       val pId = Array.sub (!itemProd, id)
                       val prod = Vector.sub (prods, pId)
                     in
                       #lhs prod = startNT
                       andalso Array.sub (!itemStart, id) = 0
                       andalso Array.sub (!itemDot, id) = Vector.length (#rhs prod)
                     end)
                  (Array.sub (colLists, n))
            in
              case startCompleted of
                [] =>
                  let
                    val lastTok = Vector.sub (tokens, n - 1)
                  in
                    EarleySyntaxError (#span lastTok, "unexpected end of input")
                  end
              | _ =>
                  let
                    val cnt = !itemCount
                    val memoPre : raw_val list list option array =
                      Array.array (cnt, NONE : raw_val list list option)
                    val memoComp : raw_val list option array =
                      Array.array (cnt, NONE : raw_val list option)

                    fun evalPrefix (id : int) : raw_val list list =
                      case Array.sub (memoPre, id) of
                        SOME res => res
                      | NONE =>
                          let
                            val bps = List.rev (Array.sub (!itemBps, id))
                            fun collectBps ([], acc) = List.rev acc
                              | collectBps (bp :: rest, acc) =
                                  if List.length acc >= maxAmbiguousReadings then List.rev acc
                                  else
                                    let
                                      val acc' =
                                        case bp of
                                          BpStart =>
                                            addDistinct eqRawValList maxAmbiguousReadings ([], acc)
                                        | BpScan (prevId, tokIdx) =>
                                            let
                                              val tkv = RVTok (Vector.sub (tokens, tokIdx))
                                              val prevs = evalPrefix prevId
                                            in
                                              List.foldl
                                                (fn (pv, a) =>
                                                   addDistinct eqRawValList maxAmbiguousReadings
                                                     (tkv :: pv, a))
                                                acc
                                                prevs
                                            end
                                        | BpComplete (prevId, childId) =>
                                            let
                                              val prevs = evalPrefix prevId
                                              val childs = evalComplete childId
                                            in
                                              List.foldl
                                                (fn (pv, a1) =>
                                                   List.foldl
                                                     (fn (cv, a2) =>
                                                        addDistinct eqRawValList maxAmbiguousReadings
                                                          (cv :: pv, a2))
                                                     a1
                                                     childs)
                                                acc
                                                prevs
                                            end
                                    in
                                      collectBps (rest, acc')
                                    end
                            val res = collectBps (bps, [])
                            val () = Array.update (memoPre, id, SOME res)
                          in
                            res
                          end

                    and evalComplete (id : int) : raw_val list =
                      case Array.sub (memoComp, id) of
                        SOME res => res
                      | NONE =>
                          let
                            val pId = Array.sub (!itemProd, id)
                            val prod = Vector.sub (prods, pId)
                            val sIdx = Array.sub (!itemStart, id)
                            val eIdx = Array.sub (!itemEnd, id)
                            val sp =
                              if sIdx < eIdx andalso eIdx <= n then
                                mergeSpan
                                  (#span (Vector.sub (tokens, sIdx)),
                                   #span (Vector.sub (tokens, eIdx - 1)))
                              else emptySpan
                            val childLists = evalPrefix id
                            val res =
                              List.rev
                                (List.foldl
                                   (fn (revVals, acc) =>
                                      let
                                        val v = #action prod (List.rev revVals, sp)
                                      in
                                        addDistinct eqRawVal maxAmbiguousReadings (v, acc)
                                      end)
                                   []
                                   childLists)
                            val () = Array.update (memoComp, id, SOME res)
                          in
                            res
                          end

                    val allResults =
                      List.rev
                        (List.foldl
                           (fn (id, acc) =>
                              List.foldl
                                (fn (v, a) =>
                                   addDistinct eqRawVal maxAmbiguousReadings (v, a))
                                acc
                                (evalComplete id))
                           []
                           startCompleted)
                  in
                    EarleyOk (allResults, !itemCount + !edgeCount)
                  end
            end
        end
    end
    handle ChartLimitExceeded =>
      EarleyLimit "Earley chart exceeded maxChartItems"

  (* ---- Grammar Construction Helpers ---- *)

  fun buildPrecIndex (precs : int list) : int IntMap.map * int =
    let
      val sorted = ListSort.sortUnique Int.compare precs
      fun go ([], idx, map) = (map, idx)
        | go (p :: rest, idx, map) = go (rest, idx + 1, IntMap.insert (map, p, idx))
    in
      go (sorted, 0, IntMap.empty)
    end

  fun exactMatchPred (accepted : string list) : tok -> bool =
    fn tk =>
      case #kind tk of
        TokText s => List.exists (fn a => a = s) accepted
      | TokMeta _ => false

  fun buildMixfixRhs
        (atomNT : int,
         precIdx : int,
         syn : Signature.syntax_spec) : gsym vector =
    let
      val aparts = annotateParts syn
      val cls = classifyParts (#parts syn)
      val len = List.length aparts
      fun toSym (idx : int, ap : annotated_part) : gsym =
        case ap of
          APTok (s, uOpt) => TermPred (exactMatchPred (tokenMatches (s, uOpt)))
        | APHole =>
            let
              val isFirst = idx = 0
              val isLast = idx = len - 1
            in
              case cls of
                ClassClosed => NT 0
              | ClassPrefix =>
                  if isLast then NT precIdx else NT 0
              | ClassPostfix =>
                  if isFirst then NT precIdx else NT 0
              | ClassInfix =>
                  if isFirst then
                    (case #assoc syn of
                       Signature.AssocLeft => NT precIdx
                     | Signature.AssocRight => NT (precIdx + 1)
                     | Signature.AssocNone => NT (precIdx + 1))
                  else if isLast then
                    (case #assoc syn of
                       Signature.AssocLeft => NT (precIdx + 1)
                     | Signature.AssocRight => NT precIdx
                     | Signature.AssocNone => NT (precIdx + 1))
                  else
                    NT 0
            end
      fun mapIdx (_, [], revAcc) = Vector.fromList (List.rev revAcc)
        | mapIdx (i, x :: xs, revAcc) = mapIdx (i + 1, xs, toSym (i, x) :: revAcc)
      val _ = atomNT
    in
      mapIdx (0, aparts, [])
    end

  (* ---- Parenthesis-Minimal Pretty.doc Printing ---- *)

  datatype node_shape =
      ShapeAtom
    | ShapePrefix of int
    | ShapePostfix of int
    | ShapeInfix of int * Signature.assoc

  datatype slot_req =
      SlotAny
    | SlotPrefixTrailing of int
    | SlotPostfixLeading of int
    | SlotInfixLeft of int * Signature.assoc
    | SlotInfixRight of int * Signature.assoc

  fun needsParens (req : slot_req, shape : node_shape) : bool =
    case (req, shape) of
      (SlotAny, _) => false
    | (_, ShapeAtom) => false
    | (SlotPrefixTrailing p, ShapePrefix c) => c < p
    | (SlotPrefixTrailing p, ShapePostfix c) => c <= p
    | (SlotPrefixTrailing p, ShapeInfix (c, _)) => c <= p
    | (SlotPostfixLeading p, ShapePostfix c) => c < p
    | (SlotPostfixLeading p, ShapePrefix c) => c <= p
    | (SlotPostfixLeading p, ShapeInfix (c, _)) => c <= p
    | (SlotInfixLeft (p, pa), ShapeInfix (c, ca)) =>
        if c > p then false
        else if c < p then true
        else not (pa = Signature.AssocLeft andalso ca = Signature.AssocLeft)
    | (SlotInfixLeft (p, _), ShapePrefix c) => c <= p
    | (SlotInfixLeft (p, _), ShapePostfix c) => c <= p
    | (SlotInfixRight (p, pa), ShapeInfix (c, ca)) =>
        if c > p then false
        else if c < p then true
        else not (pa = Signature.AssocRight andalso ca = Signature.AssocRight)
    | (SlotInfixRight (p, _), ShapePrefix c) => c <= p
    | (SlotInfixRight (p, _), ShapePostfix c) => c <= p

  fun shapeOfSyntax (syn : Signature.syntax_spec) : node_shape =
    case classifyParts (#parts syn) of
      ClassClosed => ShapeAtom
    | ClassPrefix => ShapePrefix (#precedence syn)
    | ClassPostfix => ShapePostfix (#precedence syn)
    | ClassInfix => ShapeInfix (#precedence syn, #assoc syn)

  fun slotForMixfixHole
        (syn : Signature.syntax_spec, partIdx : int, totalParts : int) : slot_req =
    let
      val cls = classifyParts (#parts syn)
      val p = #precedence syn
      val isFirst = partIdx = 0
      val isLast = partIdx = totalParts - 1
    in
      case cls of
        ClassClosed => SlotAny
      | ClassPrefix => if isLast then SlotPrefixTrailing p else SlotAny
      | ClassPostfix => if isFirst then SlotPostfixLeading p else SlotAny
      | ClassInfix =>
          if isFirst then SlotInfixLeft (p, #assoc syn)
          else if isLast then SlotInfixRight (p, #assoc syn)
          else SlotAny
    end

  fun wrapParens (d : unit Pretty.doc) : unit Pretty.doc =
    Pretty.group (Pretty.concat [Pretty.text "(", Pretty.nest 1 d, Pretty.text ")"])

  fun renderMixfixDoc
        (mode : print_mode,
         syn : Signature.syntax_spec,
         formatArg : slot_req * 'a -> unit Pretty.doc,
         args : 'a list) : unit Pretty.doc =
    let
      val aparts = annotateParts syn
      val totalParts = List.length aparts
      fun pickTok (s : string, uOpt : string option) : string =
        case (mode, uOpt) of
          (UnicodeMode, SOME u) => u
        | _ => s
      fun build (idx : int, ps : annotated_part list, remArgs : 'a list, revDocs : unit Pretty.doc list)
            : unit Pretty.doc list =
        case ps of
          [] => List.rev revDocs
        | APTok (s, uOpt) :: rest =>
            let
              val td = Pretty.text (pickTok (s, uOpt))
            in
              build (idx + 1, rest, remArgs, td :: revDocs)
            end
        | APHole :: rest =>
            (case remArgs of
               [] => build (idx + 1, rest, [], Pretty.text "_" :: revDocs)
             | a :: aRest =>
                 let
                   val slot = slotForMixfixHole (syn, idx, totalParts)
                   val ad = formatArg (slot, a)
                 in
                   build (idx + 1, rest, aRest, ad :: revDocs)
                 end)
      val pieceDocs = build (0, aparts, args, [])
      fun joinWithLine [] = Pretty.empty
        | joinWithLine [d] = d
        | joinWithLine (d :: ds) =
            let
              fun addRest ([], revAcc) = List.rev revAcc
                | addRest (x :: xs, revAcc) =
                    addRest (xs, x :: Pretty.line :: revAcc)
            in
              Pretty.group (Pretty.concat (d :: Pretty.nest 2 (Pretty.concat (addRest (ds, []))) :: []))
            end
    in
      joinWithLine pieceDocs
    end

  fun formatVarName (name : string, index : int) : string =
    if index = 0 then name
    else name ^ "_" ^ Int.toString index

  fun docTermWithMode (forceParens : bool) (opts : print_options) (sig0 : Signature.t, tm : Term.t)
        : unit Pretty.doc =
    let
      fun fmt (req : slot_req, node : Term.t) : unit Pretty.doc =
        case node of
          Term.Var v => Pretty.text (formatVarName (#name v, #index v))
        | Term.App (sym, args) =>
            let
              val info = Signature.symbolInfo (sig0, sym)
            in
              case #syntax info of
                SOME syn =>
                  if countHoles (#parts syn) = List.length args then
                    let
                      val sh = shapeOfSyntax syn
                      val body = renderMixfixDoc (#mode opts, syn, fmt, args)
                      val paren =
                        if forceParens then
                          case (req, sh) of
                            (SlotAny, _) => false
                          | (_, ShapeAtom) => false
                          | _ => true
                        else needsParens (req, sh)
                    in
                      if paren then wrapParens body else body
                    end
                  else
                    fmtCall (#name info, args)
              | NONE =>
                  if List.null args then Pretty.text (#name info)
                  else fmtCall (#name info, args)
            end

      and fmtCall (name : string, args : Term.t list) : unit Pretty.doc =
        Pretty.concat
          [Pretty.text name,
           Pretty.sequence {opening = "(", closing = ")", separator = ","}
             (List.map (fn a => fmt (SlotAny, a)) args)]
    in
      fmt (SlotAny, tm)
    end

  fun docTerm (opts : print_options) (sig0 : Signature.t, tm : Term.t) : unit Pretty.doc =
    docTermWithMode false opts (sig0, tm)

  fun printTerm (opts : print_options) (sig0 : Signature.t, tm : Term.t) : string =
    Pretty.render (Int.max (1, #width opts)) (docTerm opts (sig0, tm))

  fun printTermFunctional (sig0 : Signature.t, tm : Term.t) : string =
    let
      fun go (Term.Var v) = formatVarName (#name v, #index v)
        | go (Term.App (sym, args)) =
            let
              val info = Signature.symbolInfo (sig0, sym)
            in
              if List.null args then #name info
              else #name info ^ "(" ^ String.concatWith ", " (List.map go args) ^ ")"
            end
    in
      go tm
    end

  fun printEquation (opts : print_options) (sig0 : Signature.t, (lhs, rhs) : Term.equation) : string =
    let
      val doc =
        Pretty.group
          (Pretty.concat
             [docTerm opts (sig0, lhs),
              Pretty.text " =",
              Pretty.nest 2 (Pretty.concat [Pretty.line, docTerm opts (sig0, rhs)])])
    in
      Pretty.render (Int.max (1, #width opts)) doc
    end

  (* ---- Higher-Order Precedence Bounds & Pretty.doc Printing ---- *)

  fun computeHoPrecs (hs : HoTerm.ho_sig) : {lamPrec : int, appPrec : int} =
    let
      val allIds = HoTerm.consts hs
      fun collect (id, (minOpt, maxOpt)) =
        let
          val info = HoTerm.constInfo (hs, id)
          fun upd (p, (mn, mx)) =
            (case mn of NONE => SOME p | SOME a => SOME (Int.min (a, p)),
             case mx of NONE => SOME p | SOME b => SOME (Int.max (b, p)))
          val st1 =
            case #syntax info of
              NONE => (minOpt, maxOpt)
            | SOME syn =>
                (case classifyParts (#parts syn) of
                   ClassClosed => (minOpt, maxOpt)
                 | _ => upd (#precedence syn, (minOpt, maxOpt)))
        in
          case #binder info of
            NONE => st1
          | SOME bspec => upd (#precedence bspec, st1)
        end
    in
      case List.foldl collect (NONE, NONE) allIds of
        (SOME mn, SOME mx) => {lamPrec = mn - 10, appPrec = mx + 10}
      | _ => {lamPrec = 0, appPrec = 100}
    end

  fun docTy (mode : print_mode, fo : Signature.t, ty : HoTerm.ty) : unit Pretty.doc =
    let
      val arrowTok =
        case mode of
          AsciiMode => "->"
        | UnicodeMode => utf8Arrow
      fun fmt (needParen : bool, t0 : HoTerm.ty) : unit Pretty.doc =
        case t0 of
          HoTerm.Base sid => Pretty.text (Signature.sortName (fo, sid))
        | HoTerm.Arrow (a, b) =>
            let
              val body =
                Pretty.group
                  (Pretty.concat
                     [fmt (true, a),
                      Pretty.text (" " ^ arrowTok),
                      Pretty.nest 2 (Pretty.concat [Pretty.line, fmt (false, b)])])
            in
              if needParen then wrapParens body else body
            end
    in
      fmt (false, ty)
    end

  fun docHoTermWithMode
        (forceParens : bool)
        (opts : print_options)
        (hs : HoTerm.ho_sig, tm : HoTerm.t) : unit Pretty.doc =
    let
      val fo = HoTerm.foSig hs
      val {lamPrec, appPrec} = computeHoPrecs hs
      val freeSet =
        List.foldl
          (fn (v, s) => StringSet.add (s, formatVarName (#name v, #index v)))
          StringSet.empty
          (HoTerm.freeVars tm)

      val reservedNames =
        List.foldl
          (fn (id, s) =>
             let
               val info = HoTerm.constInfo (hs, id)
               val s1 = StringSet.add (s, #name info)
               val s2 =
                 case #binder info of
                   NONE => s1
                 | SOME b => StringSet.add (s1, #keyword b)
             in
               case #syntax info of
                 NONE => s2
               | SOME syn =>
                   List.foldl
                     (fn (Signature.Token tok, acc) => StringSet.add (acc, tok)
                       | (Signature.Hole, acc) => acc)
                     s2
                     (#parts syn)
             end)
          (StringSet.add (freeSet, "fun"))
          (HoTerm.consts hs)

      fun pickFreshName (hint : string, inScope : StringSet.set) : string =
        let
          val base = if isPureIdent hint then hint else "x"
          fun isTaken cand =
            StringSet.member (inScope, cand)
            orelse StringSet.member (reservedNames, cand)
          fun tryIdx k =
            let
              val cand = if k = 0 then base else base ^ Int.toString k
            in
              if isTaken cand then tryIdx (k + 1) else cand
            end
        in
          tryIdx 0
        end

      fun lookupBound (env : string list, idx : int) : string =
        if idx < 0 then "#" ^ Int.toString idx
        else
          let
            fun go ([], _) = "#" ^ Int.toString idx
              | go (x :: _, 0) = x
              | go (_ :: xs, k) = go (xs, k - 1)
          in
            go (env, idx)
          end

      fun formatParam (name : string, domTy : HoTerm.ty) : unit Pretty.doc =
        if #showTypes opts then
          Pretty.concat
            [Pretty.text (name ^ " : "),
             docTy (#mode opts, fo, domTy)]
        else
          Pretty.text name

      fun formatSep (sep : string) : string =
        if startsWithIdentChar sep orelse sep = "=>" then " " ^ sep
        else sep

      fun maybeWrap (req : slot_req, sh : node_shape, body : unit Pretty.doc) : unit Pretty.doc =
        let
          val paren =
            if forceParens then
              case (req, sh) of
                (SlotAny, _) => false
              | (_, ShapeAtom) => false
              | _ => true
            else needsParens (req, sh)
        in
          if paren then wrapParens body else body
        end

      fun fmt (inScope : StringSet.set, bEnv : string list)
              (req : slot_req, node : HoTerm.t) : unit Pretty.doc =
        case node of
          HoTerm.Bound k => Pretty.text (lookupBound (bEnv, k))
        | HoTerm.Free v => Pretty.text (formatVarName (#name v, #index v))
        | HoTerm.Meta mv => Pretty.text ("?" ^ formatVarName (#name mv, #index mv))
        | HoTerm.Const id =>
            let
              val info = HoTerm.constInfo (hs, id)
            in
              case #syntax info of
                SOME syn =>
                  if countHoles (#parts syn) = 0 then
                    renderMixfixDoc (#mode opts, syn, fmt (inScope, bEnv), [])
                  else Pretty.text (#name info)
              | NONE => Pretty.text (#name info)
            end
        | HoTerm.Lam (hint, domTy, body) =>
            let
              val lamTok =
                case #mode opts of
                  AsciiMode => "\\"
                | UnicodeMode => utf8Lambda
              val varName = pickFreshName (hint, inScope)
              val inScope' = StringSet.add (inScope, varName)
              val bodyDoc = fmt (inScope', varName :: bEnv) (SlotAny, body)
              val doc =
                Pretty.group
                  (Pretty.concat
                     [Pretty.text lamTok,
                      formatParam (varName, domTy),
                      Pretty.text ".",
                      Pretty.nest 2 (Pretty.concat [Pretty.line, bodyDoc])])
            in
              maybeWrap (req, ShapePrefix lamPrec, doc)
            end
        | HoTerm.App (HoTerm.Const id, HoTerm.Lam (hint, domTy, body)) =>
            let
              val info = HoTerm.constInfo (hs, id)
            in
              case #binder info of
                SOME bspec =>
                  let
                    val kw =
                      case (#mode opts, #unicodeKeyword bspec) of
                        (UnicodeMode, SOME u) => u
                      | _ => #keyword bspec
                    val varName = pickFreshName (hint, inScope)
                    val inScope' = StringSet.add (inScope, varName)
                    val p = #precedence bspec
                    val bodyDoc =
                      fmt (inScope', varName :: bEnv) (SlotPrefixTrailing p, body)
                    val doc =
                      Pretty.group
                        (Pretty.concat
                           [Pretty.text (kw ^ " "),
                            formatParam (varName, domTy),
                            Pretty.text (formatSep (#separator bspec)),
                            Pretty.nest 2 (Pretty.concat [Pretty.line, bodyDoc])])
                  in
                    maybeWrap (req, ShapePrefix p, doc)
                  end
              | NONE => fmtApp (inScope, bEnv, req, node)
            end
        | HoTerm.App _ => fmtApp (inScope, bEnv, req, node)

      and fmtApp
            (inScope : StringSet.set,
             bEnv : string list,
             req : slot_req,
             node : HoTerm.t) : unit Pretty.doc =
        let
          val (head, args) = HoTerm.stripApp node
        in
          case head of
            HoTerm.Const id =>
              let
                val info = HoTerm.constInfo (hs, id)
              in
                case #syntax info of
                  SOME syn =>
                    if countHoles (#parts syn) = List.length args then
                      let
                        val sh = shapeOfSyntax syn
                        val doc = renderMixfixDoc (#mode opts, syn, fmt (inScope, bEnv), args)
                      in
                        maybeWrap (req, sh, doc)
                      end
                    else
                      fmtJuxta (inScope, bEnv, req, node)
                | NONE => fmtJuxta (inScope, bEnv, req, node)
              end
          | _ => fmtJuxta (inScope, bEnv, req, node)
        end

      and fmtJuxta
            (inScope : StringSet.set,
             bEnv : string list,
             req : slot_req,
             node : HoTerm.t) : unit Pretty.doc =
        case node of
          HoTerm.App (f, a) =>
            let
              val fDoc = fmt (inScope, bEnv) (SlotInfixLeft (appPrec, Signature.AssocLeft), f)
              val aDoc = fmt (inScope, bEnv) (SlotInfixRight (appPrec, Signature.AssocLeft), a)
              val doc =
                Pretty.group
                  (Pretty.concat
                     [fDoc,
                      Pretty.nest 2 (Pretty.concat [Pretty.line, aDoc])])
            in
              maybeWrap (req, ShapeInfix (appPrec, Signature.AssocLeft), doc)
            end
        | _ => fmt (inScope, bEnv) (req, node)
    in
      fmt (StringSet.empty, []) (SlotAny, tm)
    end

  fun docHoTerm (opts : print_options) (hs : HoTerm.ho_sig, tm : HoTerm.t) : unit Pretty.doc =
    docHoTermWithMode false opts (hs, tm)

  fun printHoTerm (opts : print_options) (hs : HoTerm.ho_sig, tm : HoTerm.t) : string =
    Pretty.render (Int.max (1, #width opts)) (docHoTerm opts (hs, tm))

  fun printHoFunctional (hs : HoTerm.ho_sig, tm : HoTerm.t) : string =
    let
      fun go (HoTerm.Bound k) = "#" ^ Int.toString k
        | go (HoTerm.Free v) = formatVarName (#name v, #index v)
        | go (HoTerm.Meta mv) = "?" ^ formatVarName (#name mv, #index mv)
        | go (HoTerm.Const id) = #name (HoTerm.constInfo (hs, id))
        | go (HoTerm.Lam (h, _, b)) = "(\\" ^ h ^ ". " ^ go b ^ ")"
        | go (HoTerm.App (f, a)) = "(" ^ go f ^ " " ^ go a ^ ")"
    in
      go tm
    end

  fun allDistinctStrings (xs : string list) : bool =
    let
      fun go ([], _) = true
        | go (s :: rest, seen) =
            if StringSet.member (seen, s) then false
            else go (rest, StringSet.add (seen, s))
    in
      go (xs, StringSet.empty)
    end

  (* ---- First-Order Mixfix Grammar & Sort Inference ---- *)

  fun collectFoDeclaredTokens (sig0 : Signature.t, includeEq : bool) : string list =
    let
      val base = if includeEq then ["(", ")", ",", "="] else ["(", ")", ","]
      fun addSym (symId, acc) =
        let
          val info = Signature.symbolInfo (sig0, symId)
          val acc1 =
            if hasNonIdentChar (#name info) then #name info :: acc else acc
        in
          case #syntax info of
            NONE => acc1
          | SOME syn =>
              let
                val acc2 =
                  List.foldl
                    (fn (Signature.Token s, a) => s :: a
                      | (Signature.Hole, a) => a)
                    acc1
                    (#parts syn)
              in
                case #unicodeTokens syn of
                  NONE => acc2
                | SOME utoks => List.foldl (fn (u, a) => u :: a) acc2 utoks
              end
        end
    in
      List.foldl addSym base (Signature.symbols sig0)
    end

  fun buildFoGrammar
        (sig0 : Signature.t,
         varEnv : (string * Signature.sort_id) list)
        : {numNT : int, startNT : int, prods : gprod vector} =
    let
      val symIds = Signature.symbols sig0
      val varEnvMap = StringMap.fromList varEnv

      (* Collect non-closed operator precedences, reserved tokens, nullary & call names *)
      val nonClosedPrecs =
        List.foldl
          (fn (sid, acc) =>
             case #syntax (Signature.symbolInfo (sig0, sid)) of
               NONE => acc
             | SOME syn =>
                 (case classifyParts (#parts syn) of
                    ClassClosed => acc
                  | _ => #precedence syn :: acc))
          []
          symIds

      val (precMap, atomNT) = buildPrecIndex nonClosedPrecs
      val argListNT = atomNT + 1
      val numNT = atomNT + 2

      val reservedToks =
        List.foldl
          (fn (sid, m) =>
             case #syntax (Signature.symbolInfo (sig0, sid)) of
               NONE => m
             | SOME syn =>
                 let
                   val m1 =
                     List.foldl
                       (fn (Signature.Token s, a) => StringSet.add (a, s)
                         | (Signature.Hole, a) => a)
                       m
                       (#parts syn)
                 in
                   case #unicodeTokens syn of
                     NONE => m1
                   | SOME utoks =>
                       List.foldl (fn (u, a) => StringSet.add (a, u)) m1 utoks
                 end)
          (StringSet.fromList ["(", ")", ","])
          symIds

      val nullaryMap =
        List.foldl
          (fn (sid, m) =>
             let
               val info = Signature.symbolInfo (sig0, sid)
             in
               if List.null (#argSorts info) then
                 StringMap.insert (m, #name info, sid)
               else m
             end)
          StringMap.empty
          symIds

      val callSymMap =
        List.foldl
          (fn (sid, m) =>
             let
               val info = Signature.symbolInfo (sig0, sid)
             in
               if not (List.null (#argSorts info)) then
                 StringMap.insert (m, #name info, sid)
               else m
             end)
          StringMap.empty
          symIds

      val prodsRev : gprod list ref = ref ([] : gprod list)
      fun emit (p : gprod) = prodsRev := p :: !prodsRev

      (* Fallthrough productions Expr(k) -> Expr(k + 1) *)
      fun emitFallthrough k =
        if k >= atomNT then ()
        else
          (emit {
             lhs = k,
             rhs = Vector.fromList [NT (k + 1)],
             action = fn ([v], _) => v | _ => raise Signature.LogicError "Mixfix: internal arity"
           };
           emitFallthrough (k + 1))
      val () = emitFallthrough 0

      (* Parenthesized expression Atom -> "(" Expr(0) ")" *)
      val () = emit {
        lhs = atomNT,
        rhs = Vector.fromList
                [TermPred (exactMatchPred ["("]), NT 0, TermPred (exactMatchPred [")"])],
        action = fn ([_, v, _], _) => v | _ => raise Signature.LogicError "Mixfix: internal paren"
      }

      (* ArgList -> Expr(0) | ArgList "," Expr(0) *)
      val () = emit {
        lhs = argListNT,
        rhs = Vector.fromList [NT 0],
        action = fn ([RVFo t], _) => RVFoList [t]
                  | _ => raise Signature.LogicError "Mixfix: internal arglist"
      }
      val () = emit {
        lhs = argListNT,
        rhs = Vector.fromList [NT argListNT, TermPred (exactMatchPred [","]), NT 0],
        action = fn ([RVFoList ts, _, RVFo t], _) => RVFoList (ts @ [t])
                  | _ => raise Signature.LogicError "Mixfix: internal arglist2"
      }

      (* Functional call Atom -> CallSym "(" ArgList ")" *)
      val () = emit {
        lhs = atomNT,
        rhs = Vector.fromList
                [TermPred (fn tk =>
                   case #kind tk of
                     TokText s => StringMap.member (callSymMap, s)
                   | TokMeta _ => false),
                 TermPred (exactMatchPred ["("]),
                 NT argListNT,
                 TermPred (exactMatchPred [")"])],
        action = fn ([RVTok tk, _, RVFoList args, _], sp) =>
                      (case StringMap.find (callSymMap, #text tk) of
                         SOME sid => RVFo (RFoApp (sid, args, sp))
                       | NONE => raise Signature.LogicError "Mixfix: internal call")
                  | _ => raise Signature.LogicError "Mixfix: internal call2"
      }

      (* Nullary constant by name: Atom -> NullaryName *)
      val () = emit {
        lhs = atomNT,
        rhs = Vector.fromList
                [TermPred (fn tk =>
                   case #kind tk of
                     TokText s => StringMap.member (nullaryMap, s)
                   | TokMeta _ => false)],
        action = fn ([RVTok tk], sp) =>
                      (case StringMap.find (nullaryMap, #text tk) of
                         SOME sid => RVFo (RFoApp (sid, [], sp))
                       | NONE => raise Signature.LogicError "Mixfix: internal nullary")
                  | _ => raise Signature.LogicError "Mixfix: internal nullary2"
      }

      (* Variable Atom -> VarIdent *)
      val () = emit {
        lhs = atomNT,
        rhs = Vector.fromList
                [TermPred (fn tk =>
                   case #kind tk of
                     TokText s =>
                       if StringMap.member (nullaryMap, s) then false
                       else if StringMap.member (varEnvMap, s) then true
                       else
                         isPureIdent s
                         andalso not (StringSet.member (reservedToks, s))
                         andalso not (StringMap.member (callSymMap, s))
                   | TokMeta _ => false)],
        action = fn ([RVTok tk], sp) => RVFo (RFoVar (#text tk, sp))
                  | _ => raise Signature.LogicError "Mixfix: internal var"
      }

      (* Mixfix productions for every declared symbol with syntax *)
      fun emitMixfix (sid : Signature.symbol_id) : unit =
        let
          val info = Signature.symbolInfo (sig0, sid)
        in
          case #syntax info of
            NONE => ()
          | SOME syn =>
              let
                val cls = classifyParts (#parts syn)
                val lhsNT =
                  case cls of
                    ClassClosed => atomNT
                  | _ =>
                      (case IntMap.find (precMap, #precedence syn) of
                         SOME idx => idx
                       | NONE => atomNT)
                val rhs = buildMixfixRhs (atomNT, lhsNT, syn)
                fun extractArgs (vals : raw_val list) : raw_fo list =
                  List.foldr
                    (fn (RVFo t, acc) => t :: acc | (_, acc) => acc)
                    []
                    vals
              in
                emit {
                  lhs = lhsNT,
                  rhs = rhs,
                  action = fn (vals, sp) => RVFo (RFoApp (sid, extractArgs vals, sp))
                }
              end
        end
      val () = List.app emitMixfix symIds
    in
      {numNT = numNT, startNT = 0, prods = Vector.fromList (List.rev (!prodsRev))}
    end

  exception FoTypeError of span * string
  exception FoLimitError of string

  fun checkFoPair
        (opts : parse_options,
         sig0 : Signature.t,
         varEnvMap : Signature.sort_id StringMap.map,
         pair : raw_fo list)
        : (Term.t * Signature.sort_id) list parse_result =
    let
      val inferred : Signature.sort_id StringMap.map ref =
        ref (StringMap.empty : Signature.sort_id StringMap.map)

      (* Pre-pass to infer sorts of variables that appear inside any application *)
      fun collectConstraints (curDepth : int, node : raw_fo) : unit =
        if curDepth > Term.maxTermDepth then
          raise FoLimitError "Mixfix: term depth exceeds maxTermDepth"
        else
          case node of
            RFoVar _ => ()
          | RFoApp (sym, args, sp) =>
              let
                val info = Signature.symbolInfo (sig0, sym)
                val expSorts = #argSorts info
                fun walkArgs ([], []) = ()
                  | walkArgs (a :: aRest, expS :: sRest) =
                      (case a of
                         RFoVar (nm, vsp) =>
                           (case StringMap.find (varEnvMap, nm) of
                              SOME vs =>
                                if vs = expS then ()
                                else
                                  raise FoTypeError
                                    (vsp,
                                     "sort mismatch for variable \"" ^ nm ^ "\": expected "
                                     ^ Signature.sortName (sig0, expS) ^ ", got "
                                     ^ Signature.sortName (sig0, vs))
                            | NONE =>
                                (case StringMap.find (!inferred, nm) of
                                   SOME prevS =>
                                     if prevS = expS then ()
                                     else
                                       raise FoTypeError
                                         (vsp,
                                          "conflicting inferred sorts for variable \"" ^ nm ^ "\": "
                                          ^ Signature.sortName (sig0, prevS) ^ " vs "
                                          ^ Signature.sortName (sig0, expS))
                                 | NONE =>
                                     inferred := StringMap.insert (!inferred, nm, expS)))
                       | RFoApp _ => collectConstraints (curDepth + 1, a);
                       walkArgs (aRest, sRest))
                  | walkArgs _ =
                      raise FoTypeError
                        (sp,
                         "arity mismatch for symbol \"" ^ #name info ^ "\" (expected "
                         ^ Int.toString (List.length expSorts) ^ ", got "
                         ^ Int.toString (List.length args) ^ ")")
              in
                walkArgs (args, expSorts)
              end

      fun buildTerm (curDepth : int, expectedOpt : Signature.sort_id option, node : raw_fo)
            : Term.t * Signature.sort_id =
        if curDepth > Term.maxTermDepth then
          raise FoLimitError "Mixfix: term depth exceeds maxTermDepth"
        else
          case node of
            RFoVar (nm, sp) =>
              let
                val resolvedSort =
                  case StringMap.find (varEnvMap, nm) of
                    SOME s => s
                  | NONE =>
                      (case StringMap.find (!inferred, nm) of
                         SOME s => s
                       | NONE =>
                           (case expectedOpt of
                              SOME s =>
                                (inferred := StringMap.insert (!inferred, nm, s); s)
                            | NONE =>
                                (case #defaultSort opts of
                                   SOME s =>
                                     (inferred := StringMap.insert (!inferred, nm, s); s)
                                 | NONE =>
                                     raise FoTypeError
                                       (sp,
                                        "cannot determine sort for variable \"" ^ nm
                                        ^ "\" (specify varEnv or defaultSort)"))))
                val () =
                  case expectedOpt of
                    NONE => ()
                  | SOME expS =>
                      if resolvedSort = expS then ()
                      else
                        raise FoTypeError
                          (sp,
                           "sort mismatch for variable \"" ^ nm ^ "\": expected "
                           ^ Signature.sortName (sig0, expS) ^ ", got "
                           ^ Signature.sortName (sig0, resolvedSort))
              in
                (Term.Var (Term.mkVar (nm, resolvedSort)), resolvedSort)
              end
          | RFoApp (sym, args, sp) =>
              let
                val info = Signature.symbolInfo (sig0, sym)
                val expSorts = #argSorts info
                fun goArgs ([], [], revAcc) = List.rev revAcc
                  | goArgs (a :: aRest, expS :: sRest, revAcc) =
                      let
                        val (tmA, _) = buildTerm (curDepth + 1, SOME expS, a)
                      in
                        goArgs (aRest, sRest, tmA :: revAcc)
                      end
                  | goArgs _ =
                      raise FoTypeError
                        (sp,
                         "arity mismatch for symbol \"" ^ #name info ^ "\" (expected "
                         ^ Int.toString (List.length expSorts) ^ ", got "
                         ^ Int.toString (List.length args) ^ ")")
                val builtArgs = goArgs (args, expSorts, [])
                val resSort = #resultSort info
                val () =
                  case expectedOpt of
                    NONE => ()
                  | SOME expS =>
                      if resSort = expS then ()
                      else
                        raise FoTypeError
                          (sp,
                           "sort mismatch for symbol \"" ^ #name info ^ "\": expected "
                           ^ Signature.sortName (sig0, expS) ^ ", got "
                           ^ Signature.sortName (sig0, resSort))
              in
                (Term.App (sym, builtArgs), resSort)
              end

      fun knownSortOf (node : raw_fo) : Signature.sort_id option =
        case node of
          RFoApp (sym, _, _) => SOME (#resultSort (Signature.symbolInfo (sig0, sym)))
        | RFoVar (nm, _) =>
            (case StringMap.find (varEnvMap, nm) of
               SOME s => SOME s
             | NONE => StringMap.find (!inferred, nm))
    in
      (let
         val () = List.app (fn n => collectConstraints (0, n)) pair
         val sharedExpected =
           case pair of
             [lhs, rhs] =>
               (case knownSortOf lhs of
                  SOME s => SOME s
                | NONE => knownSortOf rhs)
           | _ => NONE
         val built =
           List.map
             (fn node =>
                let
                  val (tm, s) = buildTerm (0, sharedExpected, node)
                  val _ = Term.sortOf (sig0, tm)
                in
                  (tm, s)
                end)
             pair
       in
         Parsed built
       end)
      handle
        FoLimitError msg => ParseFailed (LimitExceeded msg)
      | FoTypeError (sp, msg) => ParseFailed (SyntaxError {span = sp, message = msg})
      | Signature.LogicError msg => ParseFailed (SyntaxError {span = emptySpan, message = msg})
    end

  fun validateFoOptions (opts : parse_options, sig0 : Signature.t)
        : Signature.sort_id StringMap.map parse_result =
    let
      val defOk =
        case #defaultSort opts of
          NONE => true
        | SOME s => hasSort (sig0, s)
      fun buildEnv ([], m) = Parsed m
        | buildEnv ((nm, s) :: rest, m) =
            if hasSort (sig0, s) then
              buildEnv (rest, StringMap.insert (m, nm, s))
            else
              ParseFailed
                (SyntaxError {span = emptySpan, message = "unknown sort in varEnv for \"" ^ nm ^ "\""})
    in
      if not defOk then
        ParseFailed (SyntaxError {span = emptySpan, message = "unknown defaultSort in parse_options"})
      else
        buildEnv (#varEnv opts, StringMap.empty)
    end

  fun renderFoReadings (sig0 : Signature.t, terms : Term.t list) : string list =
    let
      val parenStrs =
        List.map
          (fn t => Pretty.render 80 (docTermWithMode true defaultPrintOptions (sig0, t)))
          terms
    in
      if allDistinctStrings parenStrs then parenStrs
      else List.map (fn t => printTermFunctional (sig0, t)) terms
    end

  fun parseFoTokens
        (opts : parse_options,
         sig0 : Signature.t,
         varEnvMap : Signature.sort_id StringMap.map,
         grammar : {numNT : int, startNT : int, prods : gprod vector},
         maxChart : int,
         tokens : tok vector)
        : (raw_fo list * int) parse_result =
    case runEarley
           {numNT = #numNT grammar,
            startNT = #startNT grammar,
            prods = #prods grammar,
            maxChartItems = maxChart,
            tokens = tokens} of
      EarleyLimit msg => ParseFailed (LimitExceeded msg)
    | EarleySyntaxError (sp, msg) => ParseFailed (SyntaxError {span = sp, message = msg})
    | EarleyOk (vals, used) =>
        let
          val raws =
            List.foldr
              (fn (RVFo rf, acc) => rf :: acc | (_, acc) => acc)
              []
              vals
        in
          case raws of
            [] => ParseFailed (SyntaxError {span = emptySpan, message = "failed to parse term"})
          | _ =>
              let
                val _ = (opts, sig0, varEnvMap)
              in
                Parsed (raws, used)
              end
        end

  fun disambiguateFo
        (opts : parse_options,
         sig0 : Signature.t,
         varEnvMap : Signature.sort_id StringMap.map,
         raws : raw_fo list,
         fullSpan : span) : Term.t parse_result =
    let
      fun checkAll ([], revOk, firstErr) = (List.rev revOk, firstErr)
        | checkAll (r :: rest, revOk, firstErr) =
            (case checkFoPair (opts, sig0, varEnvMap, [r]) of
               Parsed [(tm, _)] =>
                 let
                   val revOk' =
                     if List.exists (fn prev => Term.equal (prev, tm)) revOk then revOk
                     else tm :: revOk
                 in
                   checkAll (rest, revOk', firstErr)
                 end
             | Parsed _ => checkAll (rest, revOk, firstErr)
             | ParseFailed err =>
                 checkAll (rest, revOk, case firstErr of NONE => SOME err | SOME _ => firstErr))
      val (validTerms, firstErr) = checkAll (raws, [], NONE)
    in
      case validTerms of
        [] =>
          (case firstErr of
             SOME err => ParseFailed err
           | NONE => ParseFailed (SyntaxError {span = fullSpan, message = "invalid term"}))
      | [single] => Parsed single
      | many =>
          ParseFailed
            (AmbiguousParse
               {span = fullSpan,
                readings = renderFoReadings (sig0, many)})
    end

  fun parseTerm (opts : parse_options) (sig0 : Signature.t, input : string) : Term.t parse_result =
    case validateFoOptions (opts, sig0) of
      ParseFailed err => ParseFailed err
    | Parsed varEnvMap =>
        let
          val declToks = collectFoDeclaredTokens (sig0, false)
        in
          case tokenize
                 {maxInputBytes = #maxInputBytes opts,
                  maxTokens = #maxTokens opts,
                  allowMeta = false,
                  declaredTokens = declToks}
                 input of
            ParseFailed err => ParseFailed err
          | Parsed tokens =>
              if Vector.length tokens = 0 then
                ParseFailed (SyntaxError {span = emptySpan, message = "unexpected end of input"})
              else
                let
                  val fullSpan =
                    mergeSpan
                      (#span (Vector.sub (tokens, 0)),
                       #span (Vector.sub (tokens, Vector.length tokens - 1)))
                  val grammar = buildFoGrammar (sig0, #varEnv opts)
                in
                  case parseFoTokens (opts, sig0, varEnvMap, grammar, #maxChartItems opts, tokens) of
                    ParseFailed err => ParseFailed err
                  | Parsed (raws, _) =>
                      disambiguateFo (opts, sig0, varEnvMap, raws, fullSpan)
                end
        end

  fun parseTermExn (opts : parse_options) (arg : Signature.t * string) : Term.t =
    case parseTerm opts arg of
      Parsed tm => tm
    | ParseFailed err => raise Signature.LogicError (formatError err)

  fun sliceTokens (tokens : tok vector, startIdx : int, stopIdx : int) : tok vector =
    Vector.tabulate (stopIdx - startIdx, fn i => Vector.sub (tokens, startIdx + i))

  fun parseEquation (opts : parse_options) (sig0 : Signature.t, input : string)
        : Term.equation parse_result =
    case validateFoOptions (opts, sig0) of
      ParseFailed err => ParseFailed err
    | Parsed varEnvMap =>
        let
          val declToks = collectFoDeclaredTokens (sig0, true)
        in
          case tokenize
                 {maxInputBytes = #maxInputBytes opts,
                  maxTokens = #maxTokens opts,
                  allowMeta = false,
                  declaredTokens = declToks}
                 input of
            ParseFailed err => ParseFailed err
          | Parsed tokens =>
              let
                val n = Vector.length tokens
              in
                if n = 0 then
                  ParseFailed (SyntaxError {span = emptySpan, message = "unexpected end of input"})
                else
                  let
                    fun findTopEq (i : int, depth : int, acc : int list) : int list =
                      if i >= n then List.rev acc
                      else
                        let
                          val tk = Vector.sub (tokens, i)
                        in
                          case #kind tk of
                            TokText "(" => findTopEq (i + 1, depth + 1, acc)
                          | TokText ")" =>
                              findTopEq (i + 1, if depth > 0 then depth - 1 else 0, acc)
                          | TokText "=" =>
                              if depth = 0 then findTopEq (i + 1, depth, i :: acc)
                              else findTopEq (i + 1, depth, acc)
                          | _ => findTopEq (i + 1, depth, acc)
                        end
                    val eqPositions = findTopEq (0, 0, [])
                  in
                    case eqPositions of
                      [] =>
                        let
                          val fullSpan =
                            mergeSpan
                              (#span (Vector.sub (tokens, 0)),
                               #span (Vector.sub (tokens, n - 1)))
                        in
                          ParseFailed
                            (SyntaxError {span = fullSpan, message = "expected '=' in equation"})
                        end
                    | _ :: secondIdx :: _ =>
                        ParseFailed
                          (SyntaxError
                             {span = #span (Vector.sub (tokens, secondIdx)),
                              message = "multiple top-level '=' in equation"})
                    | [eqIdx] =>
                        if eqIdx = 0 then
                          ParseFailed
                            (SyntaxError
                               {span = #span (Vector.sub (tokens, eqIdx)),
                                message = "missing left-hand side of equation"})
                        else if eqIdx + 1 >= n then
                          ParseFailed
                            (SyntaxError
                               {span = #span (Vector.sub (tokens, eqIdx)),
                                message = "missing right-hand side of equation"})
                        else
                          let
                            val lhsToks = sliceTokens (tokens, 0, eqIdx)
                            val rhsToks = sliceTokens (tokens, eqIdx + 1, n)
                            val lhsSpan =
                              mergeSpan
                                (#span (Vector.sub (lhsToks, 0)),
                                 #span (Vector.sub (lhsToks, Vector.length lhsToks - 1)))
                            val rhsSpan =
                              mergeSpan
                                (#span (Vector.sub (rhsToks, 0)),
                                 #span (Vector.sub (rhsToks, Vector.length rhsToks - 1)))
                            val grammar = buildFoGrammar (sig0, #varEnv opts)
                          in
                            case parseFoTokens
                                   (opts, sig0, varEnvMap, grammar, #maxChartItems opts, lhsToks) of
                              ParseFailed err => ParseFailed err
                            | Parsed (lhsRaws, usedLhs) =>
                                let
                                  val remBudget = #maxChartItems opts - usedLhs
                                in
                                  case parseFoTokens
                                         (opts, sig0, varEnvMap, grammar, remBudget, rhsToks) of
                                    ParseFailed err => ParseFailed err
                                  | Parsed (rhsRaws, _) =>
                                      let
                                        fun pairUp (lRaws, rRaws) =
                                          List.concat
                                            (List.map (fn l => List.map (fn r => (l, r)) rRaws) lRaws)
                                        val candidates = pairUp (lhsRaws, rhsRaws)
                                        fun checkPairs ([], revOk, firstErr) =
                                              (List.rev revOk, firstErr)
                                          | checkPairs ((l, r) :: rest, revOk, firstErr) =
                                              (case checkFoPair (opts, sig0, varEnvMap, [l, r]) of
                                                 Parsed [(lt, ls), (rt, rs)] =>
                                                   if ls <> rs then
                                                     let
                                                       val err =
                                                         SyntaxError
                                                           {span = mergeSpan (lhsSpan, rhsSpan),
                                                            message =
                                                              "equation sort mismatch: "
                                                              ^ Signature.sortName (sig0, ls)
                                                              ^ " vs "
                                                              ^ Signature.sortName (sig0, rs)}
                                                     in
                                                       checkPairs
                                                         (rest, revOk,
                                                          case firstErr of
                                                            NONE => SOME err
                                                          | SOME _ => firstErr)
                                                     end
                                                   else
                                                     let
                                                       val eqPair = (lt, rt)
                                                       val dup =
                                                         List.exists
                                                           (fn (a, b) =>
                                                              Term.equal (a, lt)
                                                              andalso Term.equal (b, rt))
                                                           revOk
                                                     in
                                                       checkPairs
                                                         (rest,
                                                          if dup then revOk else eqPair :: revOk,
                                                          firstErr)
                                                     end
                                               | Parsed _ => checkPairs (rest, revOk, firstErr)
                                               | ParseFailed err =>
                                                   checkPairs
                                                     (rest, revOk,
                                                      case firstErr of
                                                        NONE => SOME err
                                                      | SOME _ => firstErr))
                                        val (validEqs, firstErr) = checkPairs (candidates, [], NONE)
                                      in
                                        case validEqs of
                                          [] =>
                                            (case firstErr of
                                               SOME err => ParseFailed err
                                             | NONE =>
                                                 ParseFailed
                                                   (SyntaxError
                                                      {span = mergeSpan (lhsSpan, rhsSpan),
                                                       message = "invalid equation"}))
                                        | [eq] => Parsed eq
                                        | many =>
                                            let
                                              val readings =
                                                List.map
                                                  (fn (l, r) =>
                                                     Pretty.render 80
                                                       (docTermWithMode true defaultPrintOptions
                                                          (sig0, l))
                                                     ^ " = "
                                                     ^ Pretty.render 80
                                                         (docTermWithMode true defaultPrintOptions
                                                            (sig0, r)))
                                                  many
                                            in
                                              ParseFailed
                                                (AmbiguousParse
                                                   {span = mergeSpan (lhsSpan, rhsSpan),
                                                    readings = readings})
                                            end
                                      end
                                end
                          end
                  end
              end
        end

  (* ---- Higher-Order Mixfix Grammar & Unification Type Inference ---- *)

  fun collectHoDeclaredTokens (hs : HoTerm.ho_sig) : string list =
    let
      val base =
        ["(", ")", ",", "\\", utf8Lambda, "fun", "=>", ":", ".", "->", utf8Arrow]
      fun addConstToks (id, acc) =
        let
          val info = HoTerm.constInfo (hs, id)
          val acc1 =
            if hasNonIdentChar (#name info) then #name info :: acc else acc
          val acc2 =
            case #syntax info of
              NONE => acc1
            | SOME syn =>
                let
                  val a =
                    List.foldl
                      (fn (Signature.Token s, x) => s :: x
                        | (Signature.Hole, x) => x)
                      acc1
                      (#parts syn)
                in
                  case #unicodeTokens syn of
                    NONE => a
                  | SOME utoks => List.foldl (fn (u, x) => u :: x) a utoks
                end
        in
          case #binder info of
            NONE => acc2
          | SOME b =>
              let
                val a = #keyword b :: #separator b :: acc2
              in
                case #unicodeKeyword b of
                  NONE => a
                | SOME u => u :: a
              end
        end
    in
      List.foldl addConstToks base (HoTerm.consts hs)
    end

  fun mkRawHoApp (head : raw_ho, args : raw_ho list, sp : span) : raw_ho =
    List.foldl (fn (a, acc) => RHoApp (acc, a, sp)) head args

  fun buildHoGrammar (hs : HoTerm.ho_sig) : {numNT : int, startNT : int, prods : gprod vector} =
    let
      val fo = HoTerm.foSig hs
      val allIds = HoTerm.consts hs
      val {lamPrec, appPrec} = computeHoPrecs hs

      val precs0 = [lamPrec, appPrec]
      val allPrecs =
        List.foldl
          (fn (id, acc) =>
             let
               val info = HoTerm.constInfo (hs, id)
               val acc1 =
                 case #syntax info of
                   NONE => acc
                 | SOME syn =>
                     (case classifyParts (#parts syn) of
                        ClassClosed => acc
                      | _ => #precedence syn :: acc)
             in
               case #binder info of
                 NONE => acc1
               | SOME b => #precedence b :: acc1
             end)
          precs0
          allIds

      val (precMap, atomNT) = buildPrecIndex allPrecs
      val lamNT = Option.valOf (IntMap.find (precMap, lamPrec))
      val appNT = Option.valOf (IntMap.find (precMap, appPrec))
      val argListNT = atomNT + 1
      val tyNT = atomNT + 2
      val tyAtomNT = atomNT + 3
      val identListNT = atomNT + 4
      val paramGroupNT = atomNT + 5
      val numNT = atomNT + 6

      (* Tokens reserved from bare HO atom names (non-nullary mixfix / binder keywords / syntax) *)
      val reservedAtomToks =
        List.foldl
          (fn (id, m) =>
             let
               val info = HoTerm.constInfo (hs, id)
               val m1 =
                 case #syntax info of
                   NONE => m
                 | SOME syn =>
                     if countHoles (#parts syn) = 0 then m
                     else
                       let
                         val m1a =
                           List.foldl
                             (fn (Signature.Token s, a) => StringSet.add (a, s)
                               | (Signature.Hole, a) => a)
                             m
                             (#parts syn)
                       in
                         case #unicodeTokens syn of
                           NONE => m1a
                         | SOME utoks =>
                             List.foldl (fn (u, a) => StringSet.add (a, u)) m1a utoks
                       end
             in
               case #binder info of
                 NONE => m1
               | SOME b =>
                   let
                     val m2 = StringSet.add (StringSet.add (m1, #keyword b), #separator b)
                   in
                     case #unicodeKeyword b of
                       NONE => m2
                     | SOME u => StringSet.add (m2, u)
                   end
             end)
          (StringSet.fromList ["(", ")", ",", "\\", utf8Lambda, "fun", "=>", ":", ".", "->", utf8Arrow])
          allIds

      val constNameMap =
        List.foldl
          (fn (id, m) =>
             let
               val info = HoTerm.constInfo (hs, id)
             in
               StringMap.insert (m, #name info, id)
             end)
          StringMap.empty
          allIds

      val callConstMap =
        List.foldl
          (fn (id, m) =>
             let
               val info = HoTerm.constInfo (hs, id)
               val (argTys, _) = HoTerm.splitArrow (#ty info)
             in
               if not (List.null argTys) then
                 StringMap.insert (m, #name info, id)
               else m
             end)
          StringMap.empty
          allIds

      val prodsRev : gprod list ref = ref ([] : gprod list)
      fun emit (p : gprod) = prodsRev := p :: !prodsRev

      (* Fallthrough Expr(k) -> Expr(k + 1) *)
      fun emitFallthrough k =
        if k >= atomNT then ()
        else
          (emit {
             lhs = k,
             rhs = Vector.fromList [NT (k + 1)],
             action = fn ([v], _) => v | _ => raise Signature.LogicError "Mixfix: internal ho fall"
           };
           emitFallthrough (k + 1))
      val () = emitFallthrough 0

      (* Curried juxtaposition Expr(appNT) -> Expr(appNT) Atom *)
      val () = emit {
        lhs = appNT,
        rhs = Vector.fromList [NT appNT, NT atomNT],
        action = fn ([RVHo f, RVHo a], sp) => RVHo (RHoApp (f, a, sp))
                  | _ => raise Signature.LogicError "Mixfix: internal juxta"
      }

      (* Type grammar: Ty -> TyAtom | TyAtom "->" Ty *)
      val () = emit {
        lhs = tyNT,
        rhs = Vector.fromList [NT tyAtomNT],
        action = fn ([v], _) => v | _ => raise Signature.LogicError "Mixfix: internal ty1"
      }
      val () = emit {
        lhs = tyNT,
        rhs = Vector.fromList
                [NT tyAtomNT, TermPred (exactMatchPred ["->", utf8Arrow]), NT tyNT],
        action = fn ([RVTy a, _, RVTy b], _) => RVTy (HoTerm.Arrow (a, b))
                  | _ => raise Signature.LogicError "Mixfix: internal ty2"
      }
      val () = emit {
        lhs = tyAtomNT,
        rhs = Vector.fromList
                [TermPred (fn tk =>
                   case #kind tk of
                     TokText s => Option.isSome (Signature.findSort (fo, s))
                   | TokMeta _ => false)],
        action = fn ([RVTok tk], _) =>
                      (case Signature.findSort (fo, #text tk) of
                         SOME sid => RVTy (HoTerm.Base sid)
                       | NONE => raise Signature.LogicError "Mixfix: internal sort")
                  | _ => raise Signature.LogicError "Mixfix: internal sort2"
      }
      val () = emit {
        lhs = tyAtomNT,
        rhs = Vector.fromList
                [TermPred (exactMatchPred ["("]), NT tyNT, TermPred (exactMatchPred [")"])],
        action = fn ([_, v, _], _) => v | _ => raise Signature.LogicError "Mixfix: internal typaren"
      }

      (* Param identifiers: IdentList -> ParamIdent | ParamIdent IdentList *)
      fun isParamIdentTok (tk : tok) : bool =
        case #kind tk of
          TokText s =>
            isPureIdent s
            andalso not (StringSet.member (reservedAtomToks, s))
        | TokMeta _ => false

      val () = emit {
        lhs = identListNT,
        rhs = Vector.fromList [TermPred isParamIdentTok],
        action = fn ([RVTok tk], _) => RVIdents [(#text tk, #span tk)]
                  | _ => raise Signature.LogicError "Mixfix: internal id1"
      }
      val () = emit {
        lhs = identListNT,
        rhs = Vector.fromList [TermPred isParamIdentTok, NT identListNT],
        action = fn ([RVTok tk, RVIdents rest], _) => RVIdents ((#text tk, #span tk) :: rest)
                  | _ => raise Signature.LogicError "Mixfix: internal id2"
      }

      (* ParamGroup -> IdentList | IdentList ":" Ty *)
      val () = emit {
        lhs = paramGroupNT,
        rhs = Vector.fromList [NT identListNT],
        action = fn ([RVIdents ids], _) =>
                      RVParams (List.map (fn (nm, sp) => (nm, NONE, sp)) ids)
                  | _ => raise Signature.LogicError "Mixfix: internal pg1"
      }
      val () = emit {
        lhs = paramGroupNT,
        rhs = Vector.fromList [NT identListNT, TermPred (exactMatchPred [":"]), NT tyNT],
        action = fn ([RVIdents ids, _, RVTy ty], _) =>
                      RVParams (List.map (fn (nm, sp) => (nm, SOME ty, sp)) ids)
                  | _ => raise Signature.LogicError "Mixfix: internal pg2"
      }

      (* Lambda abstractions at lamNT *)
      fun foldLam (params : (string * HoTerm.ty option * span) list, body : raw_ho, sp : span)
            : raw_ho =
        List.foldr (fn ((nm, tyOpt, _), acc) => RHoLam (nm, tyOpt, acc, sp)) body params

      val () = emit {
        lhs = lamNT,
        rhs = Vector.fromList
                [TermPred (exactMatchPred ["\\", utf8Lambda]),
                 NT paramGroupNT,
                 TermPred (exactMatchPred ["."]),
                 NT lamNT],
        action = fn ([_, RVParams ps, _, RVHo body], sp) => RVHo (foldLam (ps, body, sp))
                  | _ => raise Signature.LogicError "Mixfix: internal lam1"
      }
      val () = emit {
        lhs = lamNT,
        rhs = Vector.fromList
                [TermPred (exactMatchPred ["fun"]),
                 NT paramGroupNT,
                 TermPred (exactMatchPred ["=>"]),
                 NT lamNT],
        action = fn ([_, RVParams ps, _, RVHo body], sp) => RVHo (foldLam (ps, body, sp))
                  | _ => raise Signature.LogicError "Mixfix: internal lam2"
      }

      (* Parenthesized expression Atom -> "(" Expr(0) ")" *)
      val () = emit {
        lhs = atomNT,
        rhs = Vector.fromList
                [TermPred (exactMatchPred ["("]), NT 0, TermPred (exactMatchPred [")"])],
        action = fn ([_, v, _], _) => v | _ => raise Signature.LogicError "Mixfix: internal hoparen"
      }

      (* ArgList -> Expr(0) | ArgList "," Expr(0) *)
      val () = emit {
        lhs = argListNT,
        rhs = Vector.fromList [NT 0],
        action = fn ([RVHo t], _) => RVHoList [t]
                  | _ => raise Signature.LogicError "Mixfix: internal hoarg1"
      }
      val () = emit {
        lhs = argListNT,
        rhs = Vector.fromList [NT argListNT, TermPred (exactMatchPred [","]), NT 0],
        action = fn ([RVHoList ts, _, RVHo t], _) => RVHoList (ts @ [t])
                  | _ => raise Signature.LogicError "Mixfix: internal hoarg2"
      }

      (* Functional call Atom -> CallConst "(" ArgList ")" *)
      val () = emit {
        lhs = atomNT,
        rhs = Vector.fromList
                [TermPred (fn tk =>
                   case #kind tk of
                     TokText s => StringMap.member (callConstMap, s)
                   | TokMeta _ => false),
                 TermPred (exactMatchPred ["("]),
                 NT argListNT,
                 TermPred (exactMatchPred [")"])],
        action = fn ([RVTok tk, _, RVHoList args, _], sp) =>
                      (case StringMap.find (callConstMap, #text tk) of
                         SOME id =>
                           let
                             val headNode =
                               if StringSet.member (reservedAtomToks, #text tk)
                               then RHoConst (id, #span tk)
                               else RHoIdent (#text tk, #span tk)
                           in
                             RVHo (mkRawHoApp (headNode, args, sp))
                           end
                       | NONE => raise Signature.LogicError "Mixfix: internal hocall")
                  | _ => raise Signature.LogicError "Mixfix: internal hocall2"
      }

      (* Metavariable Atom -> TokMeta *)
      val () = emit {
        lhs = atomNT,
        rhs = Vector.fromList
                [TermPred (fn tk => case #kind tk of TokMeta _ => true | TokText _ => false)],
        action = fn ([RVTok tk], sp) =>
                      (case #kind tk of
                         TokMeta nm => RVHo (RHoMeta (nm, sp))
                       | TokText _ => raise Signature.LogicError "Mixfix: internal meta")
                  | _ => raise Signature.LogicError "Mixfix: internal meta2"
      }

      (* Bare identifier or constant Atom -> AtomIdent *)
      val () = emit {
        lhs = atomNT,
        rhs = Vector.fromList
                [TermPred (fn tk =>
                   case #kind tk of
                     TokText s =>
                       if StringSet.member (reservedAtomToks, s) then false
                       else
                         isPureIdent s
                         orelse StringMap.member (constNameMap, s)
                   | TokMeta _ => false)],
        action = fn ([RVTok tk], sp) => RVHo (RHoIdent (#text tk, sp))
                  | _ => raise Signature.LogicError "Mixfix: internal hoident"
      }

      (* Mixfix and binder productions for each declared constant *)
      fun emitConstRules (id : HoTerm.ho_sym_id) : unit =
        let
          val info = HoTerm.constInfo (hs, id)
          val () =
            case #syntax info of
              NONE => ()
            | SOME syn =>
                let
                  val cls = classifyParts (#parts syn)
                  val lhsNT =
                    case cls of
                      ClassClosed => atomNT
                    | _ =>
                        (case IntMap.find (precMap, #precedence syn) of
                           SOME idx => idx
                         | NONE => atomNT)
                  val rhs = buildMixfixRhs (atomNT, lhsNT, syn)
                  fun extractArgs (vals : raw_val list) : raw_ho list =
                    List.foldr
                      (fn (RVHo t, acc) => t :: acc | (_, acc) => acc)
                      []
                      vals
                in
                  emit {
                    lhs = lhsNT,
                    rhs = rhs,
                    action = fn (vals, sp) =>
                                  RVHo (mkRawHoApp (RHoConst (id, sp), extractArgs vals, sp))
                  }
                end
        in
          case #binder info of
            NONE => ()
          | SOME bspec =>
              let
                val bNT =
                  case IntMap.find (precMap, #precedence bspec) of
                    SOME idx => idx
                  | NONE => lamNT
                val kwToks = tokenMatches (#keyword bspec, #unicodeKeyword bspec)
                fun foldBinder (params : (string * HoTerm.ty option * span) list, body : raw_ho, sp : span)
                      : raw_ho =
                  List.foldr
                    (fn ((nm, tyOpt, _), acc) =>
                       RHoApp (RHoConst (id, sp), RHoLam (nm, tyOpt, acc, sp), sp))
                    body
                    params
              in
                emit {
                  lhs = bNT,
                  rhs = Vector.fromList
                          [TermPred (exactMatchPred kwToks),
                           NT paramGroupNT,
                           TermPred (exactMatchPred [#separator bspec]),
                           NT bNT],
                  action = fn ([_, RVParams ps, _, RVHo body], sp) =>
                                RVHo (foldBinder (ps, body, sp))
                            | _ => raise Signature.LogicError "Mixfix: internal binder"
                }
              end
        end
      val () = List.app emitConstRules allIds
    in
      {numNT = numNT, startNT = 0, prods = Vector.fromList (List.rev (!prodsRev))}
    end

  (* ---- Higher-Order Hindley-Style Simple Type Inference ---- *)

  datatype itype =
      ITBase of Signature.sort_id
    | ITArrow of itype * itype
    | ITVar of int

  datatype iho =
      IBound of int
    | IFree of string * itype * span
    | IMeta of string * itype * span
    | IConst of HoTerm.ho_sym_id
    | ILam of string * itype * iho * span
    | IApp of iho * iho

  exception HoTypeError of span * string
  exception HoLimitError of string

  fun inferAndBuildHo
        (opts : ho_parse_options,
         hs : HoTerm.ho_sig,
         freeEnvMap : HoTerm.ty StringMap.map,
         metaEnvMap : HoTerm.ty StringMap.map,
         raw : raw_ho) : HoTerm.t parse_result =
    let
      val nextVar : int ref = ref 0
      val subst : itype IntMap.map ref = ref (IntMap.empty : itype IntMap.map)
      val tyEqUf : int IntMap.map ref = ref (IntMap.empty : int IntMap.map)
      val freeITypes : itype StringMap.map ref = ref (StringMap.empty : itype StringMap.map)
      val metaITypes : itype StringMap.map ref = ref (StringMap.empty : itype StringMap.map)

      fun freshTVar () : itype =
        let
          val id = !nextVar
        in
          nextVar := id + 1;
          ITVar id
        end

      fun fromTy (HoTerm.Base s) = ITBase s
        | fromTy (HoTerm.Arrow (a, b)) = ITArrow (fromTy a, fromTy b)

      fun derefWithVar (t : itype) : int option * itype =
        case t of
          ITVar id =>
            (case IntMap.find (!subst, id) of
               NONE => (SOME id, t)
             | SOME (ITVar id2) => derefWithVar (ITVar id2)
             | SOME t' => (SOME id, t'))
        | _ => (NONE, t)

      fun tyUfFind (id : int) : int =
        case IntMap.find (!tyEqUf, id) of
          NONE => id
        | SOME p => if p = id then id else tyUfFind p

      fun tyUfUnion (a : int, b : int) : unit =
        let
          val ra = tyUfFind a
          val rb = tyUfFind b
        in
          if ra = rb then ()
          else if ra < rb then tyEqUf := IntMap.insert (!tyEqUf, rb, ra)
          else tyEqUf := IntMap.insert (!tyEqUf, ra, rb)
        end

      fun occurs (tv : int, t0 : itype) : bool =
        let
          val visited : IntSet.set ref = ref IntSet.empty
          fun go (t : itype) : bool =
            case t of
              ITBase _ => false
            | ITVar id =>
                if id = tv then true
                else if IntSet.member (!visited, id) then false
                else
                  (visited := IntSet.add (!visited, id);
                   case IntMap.find (!subst, id) of
                     NONE => false
                   | SOME t' => go t')
            | ITArrow (a, b) => go a orelse go b
        in
          go t0
        end

      fun unify (sp : span, t1 : itype, t2 : itype) : unit =
        let
          val (v1Opt, d1) = derefWithVar t1
          val (v2Opt, d2) = derefWithVar t2
        in
          case (d1, d2) of
            (ITBase s1, ITBase s2) =>
              if s1 = s2 then ()
              else raise HoTypeError (sp, "type mismatch between base sorts")
          | (ITVar v1, ITVar v2) =>
              if v1 = v2 then ()
              else subst := IntMap.insert (!subst, v1, ITVar v2)
          | (ITVar v, other) =>
              if occurs (v, other) then
                raise HoTypeError (sp, "type mismatch (occurs check / infinite type)")
              else
                subst := IntMap.insert (!subst, v, other)
          | (other, ITVar v) =>
              if occurs (v, other) then
                raise HoTypeError (sp, "type mismatch (occurs check / infinite type)")
              else
                subst := IntMap.insert (!subst, v, other)
          | (ITArrow (a1, b1), ITArrow (a2, b2)) =>
              let
                val alreadyEquated =
                  case (v1Opt, v2Opt) of
                    (SOME i1, SOME i2) => tyUfFind i1 = tyUfFind i2
                  | _ => false
              in
                if alreadyEquated then ()
                else
                  (case (v1Opt, v2Opt) of
                     (SOME i1, SOME i2) => tyUfUnion (i1, i2)
                   | _ => ();
                   unify (sp, a1, a2);
                   unify (sp, b1, b2))
              end
          | _ =>
              raise HoTypeError (sp, "type mismatch between base sort and arrow type")
        end

      fun lookupBound (env : (string * itype) list, nm : string, idx : int)
            : (int * itype) option =
        case env of
          [] => NONE
        | (bNm, bTy) :: rest =>
            if bNm = nm then SOME (idx, bTy)
            else lookupBound (rest, nm, idx + 1)

      fun infer (curDepth : int, bEnv : (string * itype) list, node : raw_ho) : iho * itype =
        if curDepth > Term.maxTermDepth then
          raise HoLimitError "Mixfix: higher-order term depth exceeds maxTermDepth"
        else
          case node of
            RHoIdent (nm, sp) =>
              (case lookupBound (bEnv, nm, 0) of
                 SOME (idx, bTy) => (IBound idx, bTy)
               | NONE =>
                   (case HoTerm.findConst (hs, nm) of
                      SOME id =>
                        (IConst id, fromTy (#ty (HoTerm.constInfo (hs, id))))
                    | NONE =>
                        (case StringMap.find (freeEnvMap, nm) of
                           SOME ty =>
                             let
                               val it = fromTy ty
                             in
                               (IFree (nm, it, sp), it)
                             end
                         | NONE =>
                             let
                               val it =
                                 case StringMap.find (!freeITypes, nm) of
                                   SOME prev => prev
                                 | NONE =>
                                     let
                                       val tv = freshTVar ()
                                     in
                                       freeITypes := StringMap.insert (!freeITypes, nm, tv);
                                       tv
                                     end
                             in
                               (IFree (nm, it, sp), it)
                             end)))
          | RHoConst (id, _) =>
              (IConst id, fromTy (#ty (HoTerm.constInfo (hs, id))))
          | RHoMeta (nm, sp) =>
              (case StringMap.find (metaEnvMap, nm) of
                 SOME ty =>
                   let
                     val it = fromTy ty
                   in
                     (IMeta (nm, it, sp), it)
                   end
               | NONE =>
                   let
                     val it =
                       case StringMap.find (!metaITypes, nm) of
                         SOME prev => prev
                       | NONE =>
                           let
                             val tv = freshTVar ()
                           in
                             metaITypes := StringMap.insert (!metaITypes, nm, tv);
                             tv
                           end
                   in
                     (IMeta (nm, it, sp), it)
                   end)
          | RHoLam (nm, tyOpt, body, sp) =>
              let
                val domIt =
                  case tyOpt of
                    SOME ty => fromTy ty
                  | NONE => freshTVar ()
                val (bNode, codIt) = infer (curDepth + 1, (nm, domIt) :: bEnv, body)
              in
                (ILam (nm, domIt, bNode, sp), ITArrow (domIt, codIt))
              end
          | RHoApp (f, a, sp) =>
              let
                val (fNode, fTy) = infer (curDepth + 1, bEnv, f)
                val (aNode, aTy) = infer (curDepth + 1, bEnv, a)
                val resTy = freshTVar ()
                val () = unify (sp, fTy, ITArrow (aTy, resTy))
              in
                (IApp (fNode, aNode), resTy)
              end

      fun measureHoTy (ty0 : HoTerm.ty) : int * int =
        let
          fun go (d : int, t0 : HoTerm.ty, nAcc : int, dMax : int) : int * int =
            let
              val n1 = nAcc + 1
            in
              if n1 > Term.maxTermNodes then
                raise HoLimitError "Mixfix: inferred type exceeds maximum node count"
              else if d > Term.maxTermDepth then
                raise HoLimitError "Mixfix: inferred type exceeds maximum depth"
              else
                let
                  val dMax1 = if d > dMax then d else dMax
                in
                  case t0 of
                    HoTerm.Base _ => (n1, dMax1)
                  | HoTerm.Arrow (a, b) =>
                      let
                        val (n2, d2) = go (d + 1, a, n1, dMax1)
                      in
                        go (d + 1, b, n2, d2)
                      end
                end
            end
        in
          go (0, ty0, 0, 0)
        end

      val tySizeMemo : (int * int) IntMap.map ref = ref IntMap.empty
      val tyBuildMemo : HoTerm.ty IntMap.map ref = ref IntMap.empty
      val defaultTySizeMemo : (int * int) option ref = ref NONE

      fun getDefaultTySize () : (int * int) option =
        case !defaultTySizeMemo of
          SOME sz => SOME sz
        | NONE =>
            (case #defaultTy opts of
               NONE => NONE
             | SOME dty =>
                 let
                   val sz = measureHoTy dty
                 in
                   defaultTySizeMemo := SOME sz;
                   SOME sz
                 end)

      fun measureITy (sp : span, label : string, t0 : itype) : int * int =
        case t0 of
          ITBase _ => (1, 0)
        | ITVar id =>
            (case IntMap.find (!tySizeMemo, id) of
               SOME res => res
             | NONE =>
                 let
                   val res =
                     case IntMap.find (!subst, id) of
                       SOME t' => measureITy (sp, label, t')
                     | NONE =>
                         (case getDefaultTySize () of
                            SOME sz => sz
                          | NONE =>
                              raise HoTypeError
                                (sp,
                                 "cannot determine type for \"" ^ label
                                 ^ "\" (provide type annotation, freeEnv/metaEnv, or defaultTy)"))
                 in
                   tySizeMemo := IntMap.insert (!tySizeMemo, id, res);
                   res
                 end)
        | ITArrow (a, b) =>
            let
              val (na, da) = measureITy (sp, label, a)
              val (nb, db) = measureITy (sp, label, b)
              val n = 1 + na + nb
              val d = 1 + Int.max (da, db)
            in
              if n > Term.maxTermNodes then
                raise HoLimitError "Mixfix: inferred type exceeds maximum node count"
              else if d > Term.maxTermDepth then
                raise HoLimitError "Mixfix: inferred type exceeds maximum depth"
              else
                (n, d)
            end

      fun buildITy (sp : span, label : string, t0 : itype) : HoTerm.ty =
        case t0 of
          ITBase s => HoTerm.Base s
        | ITVar id =>
            (case IntMap.find (!tyBuildMemo, id) of
               SOME res => res
             | NONE =>
                 let
                   val res =
                     case IntMap.find (!subst, id) of
                       SOME t' => buildITy (sp, label, t')
                     | NONE =>
                         (case #defaultTy opts of
                            SOME dty => dty
                          | NONE =>
                              raise HoTypeError
                                (sp,
                                 "cannot determine type for \"" ^ label
                                 ^ "\" (provide type annotation, freeEnv/metaEnv, or defaultTy)"))
                 in
                   tyBuildMemo := IntMap.insert (!tyBuildMemo, id, res);
                   res
                 end)
        | ITArrow (a, b) =>
            HoTerm.Arrow (buildITy (sp, label, a), buildITy (sp, label, b))

      fun resolveTy (sp : span, label : string, t : itype) : HoTerm.ty =
        (ignore (measureITy (sp, label, t));
         buildITy (sp, label, t))

      fun finalize (curDepth : int, node : iho) : HoTerm.t =
        if curDepth > Term.maxTermDepth then
          raise HoLimitError "Mixfix: higher-order term depth exceeds maxTermDepth"
        else
          case node of
            IBound k => HoTerm.Bound k
          | IFree (nm, it, sp) =>
              HoTerm.Free {name = nm, index = 0, ty = resolveTy (sp, nm, it)}
          | IMeta (nm, it, sp) =>
              HoTerm.Meta {name = nm, index = 0, ty = resolveTy (sp, "?" ^ nm, it)}
          | IConst id => HoTerm.Const id
          | ILam (nm, it, b, sp) =>
              HoTerm.Lam (nm, resolveTy (sp, nm, it), finalize (curDepth + 1, b))
          | IApp (f, a) => HoTerm.App (finalize (curDepth + 1, f), finalize (curDepth + 1, a))
    in
      (let
         val (iNode, _) = infer (0, [], raw)
         val hoTm = finalize (0, iNode)
         val _ = HoTerm.typeOf (hs, hoTm)
       in
         Parsed hoTm
       end)
      handle
        HoLimitError msg => ParseFailed (LimitExceeded msg)
      | HoTypeError (sp, msg) => ParseFailed (SyntaxError {span = sp, message = msg})
      | Signature.LogicError msg =>
          ParseFailed (SyntaxError {span = rawHoSpan raw, message = msg})
    end

  fun validateHoOptions (opts : ho_parse_options, hs : HoTerm.ho_sig)
        : (HoTerm.ty StringMap.map * HoTerm.ty StringMap.map) parse_result =
    let
      val fo = HoTerm.foSig hs
      val defOk =
        case #defaultTy opts of
          NONE => true
        | SOME ty => hasValidTy (fo, ty)
      fun buildEnv (kind : string, pairs : (string * HoTerm.ty) list, m) =
        case pairs of
          [] => Parsed m
        | (nm, ty) :: rest =>
            if hasValidTy (fo, ty) then
              buildEnv (kind, rest, StringMap.insert (m, nm, ty))
            else
              ParseFailed
                (SyntaxError
                   {span = emptySpan,
                    message = "unknown sort in " ^ kind ^ " for \"" ^ nm ^ "\""})
    in
      if not defOk then
        ParseFailed
          (SyntaxError {span = emptySpan, message = "unknown sort in defaultTy"})
      else
        case buildEnv ("freeEnv", #freeEnv opts, StringMap.empty) of
          ParseFailed err => ParseFailed err
        | Parsed fMap =>
            (case buildEnv ("metaEnv", #metaEnv opts, StringMap.empty) of
               ParseFailed err => ParseFailed err
             | Parsed mMap => Parsed (fMap, mMap))
    end

  fun renderHoReadings (hs : HoTerm.ho_sig, terms : HoTerm.t list) : string list =
    let
      val pOpts : print_options = {mode = AsciiMode, width = 80, showTypes = true}
      val parenStrs =
        List.map
          (fn t => Pretty.render 80 (docHoTermWithMode true pOpts (hs, t)))
          terms
    in
      if allDistinctStrings parenStrs then parenStrs
      else List.map (fn t => printHoFunctional (hs, t)) terms
    end

  fun parseHoTerm (opts : ho_parse_options) (hs : HoTerm.ho_sig, input : string)
        : HoTerm.t parse_result =
    case validateHoOptions (opts, hs) of
      ParseFailed err => ParseFailed err
    | Parsed (freeEnvMap, metaEnvMap) =>
        let
          val declToks = collectHoDeclaredTokens hs
        in
          case tokenize
                 {maxInputBytes = #maxInputBytes opts,
                  maxTokens = #maxTokens opts,
                  allowMeta = true,
                  declaredTokens = declToks}
                 input of
            ParseFailed err => ParseFailed err
          | Parsed tokens =>
              if Vector.length tokens = 0 then
                ParseFailed (SyntaxError {span = emptySpan, message = "unexpected end of input"})
              else
                let
                  val fullSpan =
                    mergeSpan
                      (#span (Vector.sub (tokens, 0)),
                       #span (Vector.sub (tokens, Vector.length tokens - 1)))
                  val grammar = buildHoGrammar hs
                in
                  case runEarley
                         {numNT = #numNT grammar,
                          startNT = #startNT grammar,
                          prods = #prods grammar,
                          maxChartItems = #maxChartItems opts,
                          tokens = tokens} of
                    EarleyLimit msg => ParseFailed (LimitExceeded msg)
                  | EarleySyntaxError (sp, msg) =>
                      ParseFailed (SyntaxError {span = sp, message = msg})
                  | EarleyOk (vals, _) =>
                      let
                        val raws =
                          List.foldr
                            (fn (RVHo rh, acc) => rh :: acc | (_, acc) => acc)
                            []
                            vals
                        fun checkAll ([], revOk, firstErr) = (List.rev revOk, firstErr)
                          | checkAll (r :: rest, revOk, firstErr) =
                              (case inferAndBuildHo (opts, hs, freeEnvMap, metaEnvMap, r) of
                                 Parsed tm =>
                                   let
                                     val revOk' =
                                       if List.exists (fn prev => HoTerm.alphaEqual (prev, tm)) revOk
                                       then revOk
                                       else tm :: revOk
                                   in
                                     checkAll (rest, revOk', firstErr)
                                   end
                               | ParseFailed err =>
                                   checkAll
                                     (rest, revOk,
                                      case firstErr of NONE => SOME err | SOME _ => firstErr))
                        val (validTerms, firstErr) = checkAll (raws, [], NONE)
                      in
                        case validTerms of
                          [] =>
                            (case firstErr of
                               SOME err => ParseFailed err
                             | NONE =>
                                 ParseFailed
                                   (SyntaxError {span = fullSpan, message = "invalid higher-order term"}))
                        | [single] => Parsed single
                        | many =>
                            ParseFailed
                              (AmbiguousParse
                                 {span = fullSpan,
                                  readings = renderHoReadings (hs, many)})
                      end
                end
        end

  fun parseHoTermExn (opts : ho_parse_options) (arg : HoTerm.ho_sig * string) : HoTerm.t =
    case parseHoTerm opts arg of
      Parsed tm => tm
    | ParseFailed err => raise Signature.LogicError (formatError err)
end
