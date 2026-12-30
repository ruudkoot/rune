(* Pure-SML phylogenetic tree data model, Newick (NHX and BEAST comments) and
   NEXUS codecs, O(1) Euler-tour RMQ LCA, patristic distances, rooting,
   pruning, ladderization, splits, Robinson-Foulds metrics, and consensus. *)

(* Implements: BIO_PHYLO *)
structure BioPhylo :> BIO_PHYLO =
struct
  (* ---- Types ---- *)

  type node_meta = (string * string) list

  datatype node = Node of {
    id : int,
    name : string option,
    branchLength : real option,
    support : real option,
    meta : node_meta,
    children : node list
  }

  type tree = {
    name : string option,
    rooted : bool,
    root : node
  }

  type nexus_doc = {
    taxa : string vector,
    trees : tree list,
    characters : BioMsa.msa option,
    distances : {labels : string vector, matrix : Tensor.f64} option
  }

  type split = {
    taxa : string vector,
    sideA : bool vector,
    branchLength : real option
  }

  type rf_distance = {
    rf : int,
    maxRf : int,
    normalizedRf : real,
    weightedRf : real
  }

  datatype consensus_rule =
      StrictConsensus
    | MajorityRule
    | ExtendedMajorityRule
    | ThresholdConsensus of real

  type lca_index = {
    nodeIds : int vector,
    leafMap : int StringMap.map,
    eulerNode : int vector,
    eulerDepth : int vector,
    firstOcc : int vector,
    sparse : int vector vector,
    log2 : int vector
  }

  (* ---- Error Helpers ---- *)

  fun failBio (kind : BioError.kind, code : string, msg : string, lineOpt : int option) : 'a =
    BioError.fail {
      kind = kind,
      code = code,
      message = msg,
      source = NONE,
      line = lineOpt,
      offset = NONE
    }

  fun wrapExn (exn : exn) : 'a =
    case exn of
      BioError.BioError _ => raise exn
    | CharBuf.CapacityExceeded =>
        failBio (BioError.LimitExceeded, "CAPACITY_EXCEEDED", "buffer capacity exceeded in BioPhylo", NONE)
    | Subscript =>
        failBio (BioError.Format, "SUBSCRIPT", "index out of bounds in BioPhylo", NONE)
    | Size =>
        failBio (BioError.LimitExceeded, "SIZE_EXCEEDED", "allocation exceeds maximum size in BioPhylo", NONE)
    | Overflow =>
        failBio (BioError.Coordinate, "OVERFLOW", "integer overflow in BioPhylo", NONE)
    | TensorError.TensorError {message, ...} =>
        failBio (BioError.InvalidArgument, "TENSOR_ERROR", message, NONE)
    | _ =>
        failBio (BioError.Format, "PHYLO_ERROR", exnMessage exn, NONE)

  fun checkRecordBytes (lim : BioLimits.limits, n : int) : unit =
    case #maxRecordBytes lim of
      NONE => ()
    | SOME maxB =>
        if IntInf.> (IntInf.fromInt n, maxB) then
          failBio (BioError.LimitExceeded, "MAX_RECORD_BYTES",
                   "input size " ^ Int.toString n ^ " exceeds maxRecordBytes " ^ IntInf.toString maxB, NONE)
        else ()

  fun checkDepth (lim : BioLimits.limits, d : int, ctx : string) : unit =
    case #maxTreeDepth lim of
      NONE => ()
    | SOME maxD =>
        if d > maxD then
          failBio (BioError.LimitExceeded, "MAX_TREE_DEPTH",
                   ctx ^ " depth " ^ Int.toString d ^ " exceeds maxTreeDepth " ^ Int.toString maxD, NONE)
        else ()

  (* ---- Numeric / String Helpers ---- *)

  fun parseRealExact (s : string) : real option =
    let
      val t = Ascii.trim s
      val len = String.size t
    in
      if len = 0 then NONE
      else
        let
          fun getc i = if i < len then SOME (String.sub (t, i), i + 1) else NONE
        in
          case Real.scan getc 0 of
            NONE => NONE
          | SOME (r, nextPos) =>
              if nextPos = len andalso Real.isFinite r then SOME r
              else NONE
        end
    end

  fun formatRealPrec (prec : int, r : real) : string =
    if not (Real.isFinite r) then "0.0"
    else
      let
        val p = if prec < 0 then 0 else if prec > 15 then 15 else prec
        val raw = Real.fmt (StringCvt.FIX (SOME p)) r
        (* SML uses ~ for negative sign; replace with - for standard Newick *)
        val buf = CharBuf.new (String.size raw)
        val i = ref 0
        val n = String.size raw
      in
        while !i < n do
          let
            val c = String.sub (raw, !i)
          in
            CharBuf.pushChar (buf, if c = #"~" then #"-" else c);
            i := !i + 1
          end;
        CharBuf.toString buf
      end

  (* ---- Iterative Tree Node ID Assignment ---- *)

  fun reassignIds (root : node) : node =
    let
      (* Iterative post-order reconstruction using explicit work/result stacks *)
      datatype frame =
          Visit of node
        | Build of {
            name : string option,
            branchLength : real option,
            support : real option,
            meta : node_meta,
            nChildren : int
          }
      val work = ref [Visit root]
      val res : node list ref = ref []
      val nextId = ref 0
      fun popN (0, acc, xs) = (acc, xs)
        | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
        | popN (_, _, []) = raise Subscript
    in
      while not (List.null (!work)) do
        (case !work of
           Visit (Node {name, branchLength, support, meta, children, ...}) :: rest =>
             let
               val nCh = List.length children
               val f = Build {
                 name = name,
                 branchLength = branchLength,
                 support = support,
                 meta = meta,
                 nChildren = nCh
               }
               (* Push children in order so first child is visited first after Build?
                  No: stack is LIFO, so push Build first, then children in reverse! *)
               val nextWork = List.foldr (fn (ch, acc) => Visit ch :: acc) (f :: rest) children
             in
               work := nextWork
             end
         | Build {name, branchLength, support, meta, nChildren} :: rest =>
             let
               val (chList, remRes) = popN (nChildren, [], !res)
               val nid = !nextId
               val () = nextId := nid + 1
               val n = Node {
                 id = nid,
                 name = name,
                 branchLength = branchLength,
                 support = support,
                 meta = meta,
                 children = chList
               }
             in
               work := rest;
               res := n :: remRes
             end
         | [] => ());
      case !res of
        [r] => r
      | _ => failBio (BioError.Format, "REBUILD_FAILED", "internal error rebuilding tree", NONE)
    end

  (* ---- Newick Comment Parsing (NHX & BEAST) ---- *)

  fun parseNhxBody (body : string) : node_meta =
    let
      val sub = String.extract (body, 6, NONE) (* after "&&NHX:" *)
      val parts = String.fields (fn c => c = #":") sub
      fun parsePart (p : string, acc : node_meta) : node_meta =
        let
          val pt = Ascii.trim p
        in
          if pt = "" then acc
          else
            let
              val len = String.size pt
              fun findEq i =
                if i >= len then NONE
                else if String.sub (pt, i) = #"=" then SOME i
                else findEq (i + 1)
            in
              case findEq 0 of
                NONE => (pt, "") :: acc
              | SOME eqIdx =>
                  let
                    val k = Ascii.trim (String.substring (pt, 0, eqIdx))
                    val v = Ascii.trim (String.extract (pt, eqIdx + 1, NONE))
                  in
                    if k = "" then acc else (k, v) :: acc
                  end
            end
        end
    in
      List.rev (List.foldl parsePart [] parts)
    end

  fun parseBeastBody (body : string) : node_meta =
    let
      val sub = Ascii.trim (String.extract (body, 1, NONE)) (* after "&" *)
      val len = String.size sub
      val acc : node_meta ref = ref []
      val cur = CharBuf.new 32
      val braceDepth = ref 0
      val inQuote = ref false
      val quoteChar = ref #"\""
      val i = ref 0
      fun flushItem () =
        let
          val item = Ascii.trim (CharBuf.toString cur)
          val () = CharBuf.clear cur
        in
          if item = "" then ()
          else
            let
              val ilen = String.size item
              fun findEq j =
                if j >= ilen then NONE
                else if String.sub (item, j) = #"=" then SOME j
                else findEq (j + 1)
            in
              case findEq 0 of
                NONE => acc := (item, "") :: (!acc)
              | SOME eqIdx =>
                  let
                    val k = Ascii.trim (String.substring (item, 0, eqIdx))
                    val vRaw = Ascii.trim (String.extract (item, eqIdx + 1, NONE))
                    val vLen = String.size vRaw
                    val v =
                      if vLen >= 2 andalso
                         ((String.sub (vRaw, 0) = #"\"" andalso String.sub (vRaw, vLen - 1) = #"\"")
                          orelse (String.sub (vRaw, 0) = #"'" andalso String.sub (vRaw, vLen - 1) = #"'"))
                      then String.substring (vRaw, 1, vLen - 2)
                      else vRaw
                  in
                    if k = "" then () else acc := (k, v) :: (!acc)
                  end
            end
        end
    in
      while !i < len do
        let
          val c = String.sub (sub, !i)
        in
          if !inQuote then
            (CharBuf.pushChar (cur, c);
             if c = !quoteChar then inQuote := false else ();
             i := !i + 1)
          else if c = #"\"" orelse c = #"'" then
            (inQuote := true; quoteChar := c;
             CharBuf.pushChar (cur, c); i := !i + 1)
          else if c = #"{" then
            (braceDepth := !braceDepth + 1;
             CharBuf.pushChar (cur, c); i := !i + 1)
          else if c = #"}" then
            (if !braceDepth > 0 then braceDepth := !braceDepth - 1 else ();
             CharBuf.pushChar (cur, c); i := !i + 1)
          else if c = #"," andalso !braceDepth = 0 then
            (flushItem (); i := !i + 1)
          else
            (CharBuf.pushChar (cur, c); i := !i + 1)
        end;
      flushItem ();
      List.rev (!acc)
    end

  fun parseCommentMeta (body : string) : {meta : node_meta, rootHint : bool option} =
    if String.size body = 0 then {meta = [], rootHint = NONE}
    else if String.isPrefix "&&NHX:" body then
      {meta = parseNhxBody body, rootHint = NONE}
    else if Ascii.eqIgnoreCase (Ascii.trim body, "&R") then
      {meta = [], rootHint = SOME true}
    else if Ascii.eqIgnoreCase (Ascii.trim body, "&U") then
      {meta = [], rootHint = SOME false}
    else if String.sub (body, 0) = #"&" then
      {meta = parseBeastBody body, rootHint = NONE}
    else
      {meta = [], rootHint = NONE}

  (* ---- Iterative Newick Parser ---- *)

  fun parseNewickInternal (lim : BioLimits.limits, text : string, startPos : int) : (tree * int) =
    let
      val len = String.size text
      val pos = ref startPos
      val rootHint : bool option ref = ref NONE

      fun readComment () : node_meta =
        let
          val () = pos := !pos + 1 (* skip '[' *)
          val depth = ref 1
          val () = checkDepth (lim, !depth, "Newick comment")
          val buf = CharBuf.new 32
        in
          while !pos < len andalso !depth > 0 do
            let
              val c = String.sub (text, !pos)
            in
              pos := !pos + 1;
              if c = #"[" then
                (depth := !depth + 1;
                 checkDepth (lim, !depth, "Newick comment");
                 CharBuf.pushChar (buf, c))
              else if c = #"]" then
                (depth := !depth - 1;
                 if !depth > 0 then CharBuf.pushChar (buf, c) else ())
              else
                CharBuf.pushChar (buf, c)
            end;
          if !depth <> 0 then
            failBio (BioError.Format, "UNCLOSED_COMMENT", "unclosed '[' comment in Newick", NONE)
          else
            let
              val {meta, rootHint = rh} = parseCommentMeta (CharBuf.toString buf)
              val () =
                case rh of
                  SOME b => rootHint := SOME b
                | NONE => ()
            in
              meta
            end
        end

      fun skipWsAndComments (metaAcc : node_meta) : node_meta =
        let
          val acc = ref metaAcc
          val done = ref false
        in
          while not (!done) andalso !pos < len do
            let
              val c = String.sub (text, !pos)
            in
              if Ascii.isSpace c then pos := !pos + 1
              else if c = #"[" then
                let val m = readComment () in acc := !acc @ m end
              else done := true
            end;
          !acc
        end

      fun readQuotedLabel () : string =
        let
          val () = pos := !pos + 1 (* skip opening '\'' *)
          val buf = CharBuf.new 32
          val closed = ref false
        in
          while !pos < len andalso not (!closed) do
            let
              val c = String.sub (text, !pos)
            in
              pos := !pos + 1;
              if c = #"'" then
                if !pos < len andalso String.sub (text, !pos) = #"'" then
                  (CharBuf.pushChar (buf, #"'"); pos := !pos + 1)
                else
                  closed := true
              else
                CharBuf.pushChar (buf, c)
            end;
          if not (!closed) then
            failBio (BioError.Format, "UNCLOSED_QUOTE", "unclosed single-quoted label in Newick", NONE)
          else
            CharBuf.toString buf
        end

      fun isDelim c =
        c = #"(" orelse c = #")" orelse c = #"," orelse c = #":" orelse
        c = #";" orelse c = #"[" orelse c = #"]" orelse c = #"'" orelse Ascii.isSpace c

      fun readUnquotedToken () : string =
        let
          val buf = CharBuf.new 24
        in
          while !pos < len andalso not (isDelim (String.sub (text, !pos))) do
            (CharBuf.pushChar (buf, String.sub (text, !pos));
             pos := !pos + 1);
          CharBuf.toString buf
        end

      fun readOptionalLabel (isInternal : bool) : string option * real option * bool =
        let
          val () =
            while !pos < len andalso Ascii.isSpace (String.sub (text, !pos)) do
              pos := !pos + 1
        in
          if !pos >= len then (NONE, NONE, false)
          else
            let
              val c = String.sub (text, !pos)
            in
              if c = #"'" then
                (SOME (readQuotedLabel ()), NONE, true)
              else if isDelim c then
                (NONE, NONE, false)
              else
                let
                  val tok = readUnquotedToken ()
                in
                  if isInternal then
                    case parseRealExact tok of
                      SOME r => (NONE, SOME r, true)
                    | NONE => (SOME tok, NONE, true)
                  else
                    (SOME tok, NONE, true)
                end
            end
        end

      fun readOptionalBranchLength (metaAcc : node_meta) : real option * node_meta =
        let
          val m1 = skipWsAndComments metaAcc
        in
          if !pos < len andalso String.sub (text, !pos) = #":" then
            let
              val () = pos := !pos + 1
              val m2 = skipWsAndComments m1
              val tok = readUnquotedToken ()
              val lenVal =
                case parseRealExact tok of
                  SOME r => r
                | NONE =>
                    failBio (BioError.Format, "INVALID_BRANCH_LENGTH",
                             "invalid Newick branch length '" ^ tok ^ "'", NONE)
              val m3 = skipWsAndComments m2
            in
              (SOME lenVal, m3)
            end
          else
            (NONE, m1)
        end

      (* Iterative stack of open parent child lists *)
      val stack : node list list ref = ref []
      val currentChildren : node list ref = ref []
      val rootNode : node option ref = ref NONE
      val nextId = ref 0

      (* State: ExpectNode (at start of tree, after '(', or after ',')
                AfterSubtree (just completed a leaf or ')...') *)
      datatype state = ExpectNode | AfterSubtree
      val st = ref ExpectNode
      val finished = ref false

      fun newNode (nameOpt, lenOpt, supOpt, meta, children) : node =
        let
          val nid = !nextId
          val () = nextId := nid + 1
        in
          Node {
            id = nid,
            name = nameOpt,
            branchLength = lenOpt,
            support = supOpt,
            meta = meta,
            children = children
          }
        end
    in
      while not (!finished) do
        (case !st of
           ExpectNode =>
             let
               val m0 = skipWsAndComments []
             in
               if !pos >= len then
                 failBio (BioError.Format, "UNEXPECTED_EOF", "unexpected end of Newick tree", NONE)
               else if String.sub (text, !pos) = #"(" then
                 let
                   val () = pos := !pos + 1
                   val newDepth = List.length (!stack) + 1
                   val () = checkDepth (lim, newDepth, "Newick tree")
                 in
                   stack := (!currentChildren) :: (!stack);
                   currentChildren := []
                 end
               else
                 (* Leaf (possibly anonymous empty label before ':', ',', ')', ';') *)
                 let
                   val (nameOpt, _, _) = readOptionalLabel false
                   val m1 = skipWsAndComments m0
                   val (lenOpt, m2) = readOptionalBranchLength m1
                   val nd = newNode (nameOpt, lenOpt, NONE, m2, [])
                 in
                   if List.null (!stack) then
                     (rootNode := SOME nd; st := AfterSubtree)
                   else
                     (currentChildren := nd :: (!currentChildren); st := AfterSubtree)
                 end
             end
         | AfterSubtree =>
             let
               val m0 = skipWsAndComments []
             in
               if !pos >= len then
                 failBio (BioError.Format, "MISSING_SEMICOLON", "Newick tree missing terminating ';'", NONE)
               else
                 let
                   val c = String.sub (text, !pos)
                 in
                   if c = #"," then
                     (if List.null (!stack) then
                        failBio (BioError.Format, "UNEXPECTED_COMMA", "unexpected ',' outside parentheses in Newick", NONE)
                      else
                        (pos := !pos + 1;
                         if not (List.null m0) then
                           (* attach trailing comment before ',' to the last sibling *)
                           (case !currentChildren of
                              Node {id, name, branchLength, support, meta, children} :: rest =>
                                currentChildren :=
                                  Node {
                                    id = id, name = name, branchLength = branchLength,
                                    support = support, meta = meta @ m0, children = children
                                  } :: rest
                            | [] => ())
                         else ();
                         st := ExpectNode))
                   else if c = #")" then
                     (case !stack of
                        [] =>
                          failBio (BioError.Format, "UNMATCHED_RPAREN", "unmatched ')' in Newick", NONE)
                      | parentChildren :: restStack =>
                          let
                            val () = pos := !pos + 1
                            val kids = List.rev (!currentChildren)
                            val mBeforeLbl = skipWsAndComments m0
                            val (nameOpt, supOpt, _) = readOptionalLabel true
                            val m1 = skipWsAndComments mBeforeLbl
                            val (lenOpt, m2) = readOptionalBranchLength m1
                            val nd = newNode (nameOpt, lenOpt, supOpt, m2, kids)
                          in
                            stack := restStack;
                            currentChildren := nd :: parentChildren;
                            if List.null restStack then
                              rootNode := SOME nd
                            else ();
                            st := AfterSubtree
                          end)
                   else if c = #";" then
                     if not (List.null (!stack)) then
                       failBio (BioError.Format, "UNCLOSED_LPAREN", "unclosed '(' before ';' in Newick", NONE)
                     else
                       let
                         val () = pos := !pos + 1
                         val finalRoot =
                           case !rootNode of
                             SOME (Node {id, name, branchLength, support, meta, children}) =>
                               Node {
                                 id = id, name = name, branchLength = branchLength,
                                 support = support, meta = meta @ m0, children = children
                               }
                           | NONE =>
                               (case !currentChildren of
                                  [Node {id, name, branchLength, support, meta, children}] =>
                                    Node {
                                      id = id, name = name, branchLength = branchLength,
                                      support = support, meta = meta @ m0, children = children
                                    }
                                | _ => failBio (BioError.Format, "EMPTY_NEWICK", "empty Newick tree", NONE))
                       in
                         rootNode := SOME finalRoot;
                         finished := true
                       end
                   else
                     failBio (BioError.Format, "UNEXPECTED_TOKEN",
                              "unexpected character '" ^ String.str c ^ "' in Newick", NONE)
                 end
             end);

      case !rootNode of
        NONE => failBio (BioError.Format, "EMPTY_NEWICK", "empty Newick tree", NONE)
      | SOME r =>
          let
            val Node {children, ...} = r
            val isRooted =
              case !rootHint of
                SOME b => b
              | NONE => List.length children <= 2
          in
            ({name = NONE, rooted = isRooted, root = r}, !pos)
          end
    end

  fun skipTrailingNewick (lim : BioLimits.limits, text : string, startPos : int) : int =
    let
      val len = String.size text
      val pos = ref startPos
      val done = ref false
    in
      while not (!done) andalso !pos < len do
        let
          val c = String.sub (text, !pos)
        in
          if Ascii.isSpace c then pos := !pos + 1
          else if c = #"[" then
            let
              val () = pos := !pos + 1
              val depth = ref 1
              val () = checkDepth (lim, !depth, "Newick comment")
            in
              while !pos < len andalso !depth > 0 do
                let val ch = String.sub (text, !pos)
                in
                  pos := !pos + 1;
                  if ch = #"[" then
                    (depth := !depth + 1; checkDepth (lim, !depth, "Newick comment"))
                  else if ch = #"]" then
                    depth := !depth - 1
                  else ()
                end;
              if !depth <> 0 then
                failBio (BioError.Format, "UNCLOSED_COMMENT", "unclosed '[' comment in Newick", NONE)
              else ()
            end
          else done := true
        end;
      !pos
    end

  fun parseNewick (lim : BioLimits.limits) (text : string) : tree =
    (BioLimits.validate lim;
     checkRecordBytes (lim, String.size text);
     let
       val (t, nextPos) = parseNewickInternal (lim, text, 0)
       val rem = skipTrailingNewick (lim, text, nextPos)
     in
       if rem < String.size text then
         failBio (BioError.Format, "TRAILING_DATA",
                  "unexpected trailing characters after Newick tree", NONE)
       else t
     end)
    handle exn => wrapExn exn

  fun parseNewickMany (lim : BioLimits.limits) (text : string) : tree list =
    (BioLimits.validate lim;
     checkRecordBytes (lim, String.size text);
     let
       val len = String.size text
       val acc : tree list ref = ref []
       fun hasMore (p : int) : bool =
         skipTrailingNewick (lim, text, p) < len
       val pos = ref 0
     in
       if not (hasMore 0) then
         failBio (BioError.Format, "EMPTY_NEWICK", "no Newick trees found in input", NONE)
       else ();
       while hasMore (!pos) do
         let
           val (t, nextPos) = parseNewickInternal (lim, text, !pos)
         in
           acc := t :: (!acc);
           pos := nextPos
         end;
       List.rev (!acc)
     end)
    handle exn => wrapExn exn

  (* ---- Iterative Newick Formatter ---- *)

  fun needsQuoting (s : string) : bool =
    let
      val n = String.size s
      fun loop i =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in
            if Ascii.isSpace c orelse c = #"(" orelse c = #")" orelse
               c = #":" orelse c = #";" orelse c = #"," orelse
               c = #"[" orelse c = #"]" orelse c = #"'"
            then true
            else loop (i + 1)
          end
    in
      n > 0 andalso loop 0
    end

  fun formatNewickLabel (s : string) : string =
    if not (needsQuoting s) then s
    else
      let
        val n = String.size s
        val buf = CharBuf.new (n + 4)
        val i = ref 0
      in
        CharBuf.pushChar (buf, #"'");
        while !i < n do
          let val c = String.sub (s, !i)
          in
            if c = #"'" then CharBuf.pushString (buf, "''")
            else CharBuf.pushChar (buf, c);
            i := !i + 1
          end;
        CharBuf.pushChar (buf, #"'");
        CharBuf.toString buf
      end

  fun formatMetaValue (v : string) : string =
    let
      val n = String.size v
      val isVector = n >= 2 andalso String.sub (v, 0) = #"{" andalso String.sub (v, n - 1) = #"}"
      fun needsQ i =
        if i >= n then false
        else
          let val c = String.sub (v, i) in
            if c = #"," orelse c = #"=" orelse c = #"[" orelse c = #"]"
               orelse c = #"\"" orelse c = #"'" orelse Ascii.isSpace c
            then true
            else needsQ (i + 1)
          end
      fun hasDQuote i =
        if i >= n then false
        else if String.sub (v, i) = #"\"" then true
        else hasDQuote (i + 1)
    in
      if isVector orelse not (needsQ 0) then v
      else if not (hasDQuote 0) then "\"" ^ v ^ "\""
      else "'" ^ v ^ "'"
    end

  fun formatMetaComment (meta : node_meta) : string =
    case meta of
      [] => ""
    | _ =>
        let
          val parts = List.map (fn (k, v) => k ^ "=" ^ formatMetaValue v) meta
        in
          "[&" ^ String.concatWith "," parts ^ "]"
        end

  fun formatNewick {includeMeta : bool, precision : int} ({root, ...} : tree) : string =
    let
      datatype emit_item =
          VisitNode of node
        | EmitChar of char
        | EmitStr of string
        | EmitSuffix of node
      val stack : emit_item list ref = ref [VisitNode root, EmitChar #";"]
      val buf = CharBuf.new 128

      fun emitNodeSuffix (Node {name, branchLength, support, meta, children, ...}) : unit =
        let
          val isInternal = not (List.null children)
          val () =
            case name of
              SOME nm => CharBuf.pushString (buf, formatNewickLabel nm)
            | NONE =>
                if isInternal then
                  case support of
                    SOME sv => CharBuf.pushString (buf, formatRealPrec (precision, sv))
                  | NONE => ()
                else ()
          val () =
            if includeMeta andalso not (List.null meta) then
              CharBuf.pushString (buf, formatMetaComment meta)
            else ()
          val () =
            case branchLength of
              SOME bl =>
                (CharBuf.pushChar (buf, #":");
                 CharBuf.pushString (buf, formatRealPrec (precision, bl)))
            | NONE => ()
        in
          ()
        end
    in
      while not (List.null (!stack)) do
        (case !stack of
           EmitChar c :: rest => (CharBuf.pushChar (buf, c); stack := rest)
         | EmitStr s :: rest => (CharBuf.pushString (buf, s); stack := rest)
         | EmitSuffix nd :: rest => (emitNodeSuffix nd; stack := rest)
         | VisitNode (nd as Node {children, ...}) :: rest =>
             (case children of
                [] =>
                  (emitNodeSuffix nd; stack := rest)
              | _ =>
                  let
                    fun buildKids ([], acc) = acc
                      | buildKids ([c], acc) = VisitNode c :: acc
                      | buildKids (c :: cs, acc) = VisitNode c :: EmitChar #"," :: buildKids (cs, acc)
                    val inner = buildKids (children, [EmitChar #")", EmitSuffix nd])
                  in
                    stack := (EmitChar #"(" :: inner) @ rest
                  end)
         | [] => ());
      CharBuf.toString buf
    end
    handle exn => wrapExn exn

  (* ---- NEXUS Parser & Formatter ---- *)

  fun parseNexus (lim : BioLimits.limits) (text : string) : nexus_doc =
    (BioLimits.validate lim;
     checkRecordBytes (lim, String.size text);
     let
       val len = String.size text
       val pos = ref 0

       fun skipComment () : unit =
         let
           val () = pos := !pos + 1 (* '[' *)
           val depth = ref 1
           val () = checkDepth (lim, !depth, "NEXUS comment")
         in
           while !pos < len andalso !depth > 0 do
             let val c = String.sub (text, !pos)
             in
               pos := !pos + 1;
               if c = #"[" then
                 (depth := !depth + 1; checkDepth (lim, !depth, "NEXUS comment"))
               else if c = #"]" then
                 depth := !depth - 1
               else ()
             end;
           if !depth <> 0 then
             failBio (BioError.Format, "UNCLOSED_NEXUS_COMMENT", "unclosed '[' comment in NEXUS", NONE)
           else ()
         end

       fun skipWsComments () : unit =
         let
           val done = ref false
         in
           while not (!done) andalso !pos < len do
             let val c = String.sub (text, !pos)
             in
               if Ascii.isSpace c then pos := !pos + 1
               else if c = #"[" then skipComment ()
               else done := true
             end
         end

       fun readWord () : string option =
         (skipWsComments ();
          if !pos >= len then NONE
          else
            let
              val c = String.sub (text, !pos)
            in
              if c = #";" then
                (pos := !pos + 1; SOME ";")
              else if c = #"=" then
                (pos := !pos + 1; SOME "=")
              else if c = #"," then
                (pos := !pos + 1; SOME ",")
              else if c = #"'" then
                let
                  val () = pos := !pos + 1
                  val buf = CharBuf.new 16
                  val closed = ref false
                in
                  while !pos < len andalso not (!closed) do
                    let val ch = String.sub (text, !pos)
                    in
                      pos := !pos + 1;
                      if ch = #"'" then
                        if !pos < len andalso String.sub (text, !pos) = #"'" then
                          (CharBuf.pushChar (buf, #"'"); pos := !pos + 1)
                        else closed := true
                      else CharBuf.pushChar (buf, ch)
                    end;
                  if not (!closed) then
                    failBio (BioError.Format, "UNCLOSED_QUOTE", "unclosed single-quoted token in NEXUS", NONE)
                  else SOME (CharBuf.toString buf)
                end
              else if c = #"\"" then
                let
                  val () = pos := !pos + 1
                  val buf = CharBuf.new 16
                  val closed = ref false
                in
                  while !pos < len andalso not (!closed) do
                    let val ch = String.sub (text, !pos)
                    in
                      pos := !pos + 1;
                      if ch = #"\"" then closed := true
                      else CharBuf.pushChar (buf, ch)
                    end;
                  if not (!closed) then
                    failBio (BioError.Format, "UNCLOSED_QUOTE", "unclosed double-quoted token in NEXUS", NONE)
                  else SOME (CharBuf.toString buf)
                end
              else
                let
                  val buf = CharBuf.new 16
                  val stop = ref false
                in
                  while not (!stop) andalso !pos < len do
                    let val ch = String.sub (text, !pos)
                    in
                      if Ascii.isSpace ch orelse ch = #";" orelse ch = #"=" orelse
                         ch = #"," orelse ch = #"[" orelse ch = #"'" orelse ch = #"\""
                      then stop := true
                      else (CharBuf.pushChar (buf, ch); pos := !pos + 1)
                    end;
                  SOME (CharBuf.toString buf)
                end
            end)

       fun readUntilSemicolon () : string list =
         let
           val acc : string list ref = ref []
           val done = ref false
         in
           while not (!done) do
             (case readWord () of
                NONE => failBio (BioError.Format, "UNEXPECTED_EOF", "unexpected EOF before ';' in NEXUS", NONE)
              | SOME ";" => done := true
              | SOME tok => acc := tok :: (!acc));
           List.rev (!acc)
         end

       (* Read raw Newick expression up to ';' preserving [&R], [&U], NHX, BEAST *)
       fun readRawNewickExpr () : string =
         let
           val () = skipWsComments ()
           val buf = CharBuf.new 128
           val inQuote = ref false
           val commentDepth = ref 0
           val done = ref false
         in
           while not (!done) andalso !pos < len do
             let val c = String.sub (text, !pos)
             in
               pos := !pos + 1;
               if !inQuote then
                 (CharBuf.pushChar (buf, c);
                  if c = #"'" then
                    if !pos < len andalso String.sub (text, !pos) = #"'" then
                      (CharBuf.pushChar (buf, #"'"); pos := !pos + 1)
                    else inQuote := false
                  else ())
               else if !commentDepth > 0 then
                 (CharBuf.pushChar (buf, c);
                  if c = #"[" then
                    (commentDepth := !commentDepth + 1;
                     checkDepth (lim, !commentDepth, "NEXUS tree comment"))
                  else if c = #"]" then
                    commentDepth := !commentDepth - 1
                  else ())
               else if c = #"'" then
                 (inQuote := true; CharBuf.pushChar (buf, c))
               else if c = #"[" then
                 (commentDepth := 1; checkDepth (lim, 1, "NEXUS tree comment");
                  CharBuf.pushChar (buf, c))
               else if c = #";" then
                 (CharBuf.pushChar (buf, #";"); done := true)
               else
                 CharBuf.pushChar (buf, c)
             end;
           if not (!done) then
             failBio (BioError.Format, "UNTERMINATED_TREE", "unterminated TREE command in NEXUS", NONE)
           else
             CharBuf.toString buf
         end

       fun applyTranslate (trans : string StringMap.map, root : node) : node =
         let
           datatype frame =
               TVisit of node
             | TBuild of {
                 id : int,
                 name : string option,
                 branchLength : real option,
                 support : real option,
                 meta : node_meta,
                 nChildren : int
               }
           val work = ref [TVisit root]
           val res : node list ref = ref []
           fun popN (0, acc, xs) = (acc, xs)
             | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
             | popN (_, _, []) = raise Subscript
         in
           while not (List.null (!work)) do
             (case !work of
                TVisit (Node {id, name, branchLength, support, meta, children}) :: rest =>
                  let
                    val newName =
                      if List.null children then
                        case name of
                          SOME k =>
                            (case StringMap.find (trans, k) of
                               SOME mapped => SOME mapped
                             | NONE => SOME k)
                        | NONE => NONE
                      else name
                    val f = TBuild {
                      id = id, name = newName, branchLength = branchLength,
                      support = support, meta = meta, nChildren = List.length children
                    }
                  in
                    work := List.foldr (fn (c, acc) => TVisit c :: acc) (f :: rest) children
                  end
              | TBuild {id, name, branchLength, support, meta, nChildren} :: rest =>
                  let
                    val (kids, rem) = popN (nChildren, [], !res)
                    val nd = Node {
                      id = id, name = name, branchLength = branchLength,
                      support = support, meta = meta, children = kids
                    }
                  in
                    work := rest;
                    res := nd :: rem
                  end
              | [] => ());
           case !res of
             [r] => r
           | _ => root
         end

       (* Validate #NEXUS header *)
       val () =
         case readWord () of
           SOME hdr =>
             if Ascii.eqIgnoreCase (hdr, "#NEXUS") then ()
             else failBio (BioError.Format, "INVALID_NEXUS_HEADER", "expected #NEXUS header", NONE)
         | NONE => failBio (BioError.Format, "EMPTY_NEXUS", "empty NEXUS input", NONE)

       val taxaRef : string list ref = ref []
       val treesRef : tree list ref = ref []
       val msaRef : BioMsa.msa option ref = ref NONE
       val distRef : {labels : string vector, matrix : Tensor.f64} option ref = ref NONE

       fun isEndTok s = Ascii.eqIgnoreCase (s, "END") orelse Ascii.eqIgnoreCase (s, "ENDBLOCK")

       fun expectSemi () =
         case readWord () of
           SOME ";" => ()
         | _ => failBio (BioError.Format, "EXPECTED_SEMICOLON", "expected ';' in NEXUS block", NONE)

       fun skipBlock () =
         let val done = ref false
         in
           while not (!done) do
             (case readWord () of
                NONE => failBio (BioError.Format, "UNCLOSED_BLOCK", "unclosed NEXUS block", NONE)
              | SOME tok =>
                  if isEndTok tok then (expectSemi (); done := true)
                  else if tok = ";" then ()
                  else ignore (readUntilSemicolon ()))
         end

       fun parseKeyValues (toks : string list) : (string * string) list =
         case toks of
           k :: "=" :: v :: rest => (Ascii.toUpper k, v) :: parseKeyValues rest
         | _ :: rest => parseKeyValues rest
         | [] => []

       fun parseTaxaBlock () =
         let val done = ref false
         in
           while not (!done) do
             (case readWord () of
                NONE => failBio (BioError.Format, "UNCLOSED_TAXA", "unclosed TAXA block", NONE)
              | SOME cmd =>
                  if isEndTok cmd then (expectSemi (); done := true)
                  else if cmd = ";" then ()
                  else if Ascii.eqIgnoreCase (cmd, "TAXLABELS") then
                    let val labs = List.filter (fn s => s <> ",") (readUntilSemicolon ())
                    in taxaRef := labs
                    end
                  else ignore (readUntilSemicolon ()))
         end

       fun parseTreesBlock () =
         let
           val transRef : string StringMap.map ref = ref StringMap.empty
           val done = ref false
         in
           while not (!done) do
             (case readWord () of
                NONE => failBio (BioError.Format, "UNCLOSED_TREES", "unclosed TREES block", NONE)
              | SOME cmd =>
                  if isEndTok cmd then (expectSemi (); done := true)
                  else if cmd = ";" then ()
                  else if Ascii.eqIgnoreCase (cmd, "TRANSLATE") then
                    let
                      val toks = List.filter (fn s => s <> ",") (readUntilSemicolon ())
                      fun addPairs (k :: v :: rest, m) =
                            addPairs (rest, StringMap.insert (m, k, v))
                        | addPairs ([], m) = m
                        | addPairs ([_], _) =
                            failBio (BioError.Format, "INVALID_TRANSLATE", "odd token count in TRANSLATE", NONE)
                    in
                      transRef := addPairs (toks, !transRef)
                    end
                  else if Ascii.eqIgnoreCase (cmd, "TREE") orelse Ascii.eqIgnoreCase (cmd, "UTREE") then
                    let
                      val t1 =
                        case readWord () of
                          SOME "*" => readWord ()
                        | other => other
                      val treeName =
                        case t1 of
                          SOME nm => nm
                        | NONE => failBio (BioError.Format, "MISSING_TREE_NAME", "missing tree name in TREES block", NONE)
                      val () =
                        case readWord () of
                          SOME "=" => ()
                        | _ => failBio (BioError.Format, "EXPECTED_EQ", "expected '=' after tree name", NONE)
                      val rawNewick = readRawNewickExpr ()
                      val parsed = parseNewick lim rawNewick
                      val finalRoot =
                        if StringMap.isEmpty (!transRef) then #root parsed
                        else applyTranslate (!transRef, #root parsed)
                      val finalRooted =
                        if Ascii.eqIgnoreCase (cmd, "UTREE") then false
                        else #rooted parsed
                      val tr = {name = SOME treeName, rooted = finalRooted, root = finalRoot}
                    in
                      treesRef := tr :: (!treesRef)
                    end
                  else ignore (readUntilSemicolon ()))
         end

       fun parseCharactersBlock () =
         let
           val alphaRef : BioSeq.alphabet ref = ref BioSeq.Dna
           val interleaveRef : bool ref = ref false
           val done = ref false
           fun applyFormat kvs =
             List.app (fn (k, v) =>
               let val vu = Ascii.toUpper v
               in
                 if k = "DATATYPE" then
                   if vu = "DNA" orelse vu = "NUCLEOTIDE" then alphaRef := BioSeq.Dna
                   else if vu = "RNA" then alphaRef := BioSeq.Rna
                   else if vu = "PROTEIN" then alphaRef := BioSeq.Protein
                   else alphaRef := BioSeq.Custom
                 else ()
               end) kvs
           fun scanFormat toks =
             (applyFormat (parseKeyValues toks);
              List.app (fn t => if Ascii.eqIgnoreCase (t, "INTERLEAVE") then interleaveRef := true else ()) toks)
         in
           while not (!done) do
             (case readWord () of
                NONE => failBio (BioError.Format, "UNCLOSED_CHARACTERS", "unclosed CHARACTERS/DATA block", NONE)
              | SOME cmd =>
                  if isEndTok cmd then (expectSemi (); done := true)
                  else if cmd = ";" then ()
                  else if Ascii.eqIgnoreCase (cmd, "FORMAT") then
                    scanFormat (readUntilSemicolon ())
                  else if Ascii.eqIgnoreCase (cmd, "TAXLABELS") then
                    taxaRef := List.filter (fn s => s <> ",") (readUntilSemicolon ())
                  else if Ascii.eqIgnoreCase (cmd, "MATRIX") then
                    let
                      val toks = readUntilSemicolon ()
                      (* In MATRIX, pairs (label, seqChunk) appear; interleaved repeats labels *)
                      val orderRef : string list ref = ref []
                      val seqMapRef : CharBuf.t StringMap.map ref = ref StringMap.empty
                      fun addChunk (lab : string, seqPart : string) =
                        case StringMap.find (!seqMapRef, lab) of
                          SOME buf => CharBuf.pushString (buf, seqPart)
                        | NONE =>
                            let
                              val buf = CharBuf.new (String.size seqPart)
                            in
                              CharBuf.pushString (buf, seqPart);
                              orderRef := lab :: (!orderRef);
                              seqMapRef := StringMap.insert (!seqMapRef, lab, buf)
                            end
                      fun loop [] = ()
                        | loop (lab :: s :: rest) = (addChunk (lab, s); loop rest)
                        | loop [_] =
                            failBio (BioError.Format, "INVALID_MATRIX", "odd token count in NEXUS CHARACTERS MATRIX", NONE)
                      val () = loop toks
                      val orderedLabs = List.rev (!orderRef)
                      val () = if List.null (!taxaRef) then taxaRef := orderedLabs else ()
                      val alpha = !alphaRef
                      val rows =
                        List.map (fn lab =>
                          let
                            val buf = valOf (StringMap.find (!seqMapRef, lab))
                            val seqStr = CharBuf.toString buf
                          in
                            {
                              id = lab,
                              description = NONE,
                              aligned = BioSeq.fromStringLenient alpha seqStr
                            }
                          end) orderedLabs
                    in
                      msaRef := SOME (BioMsa.fromRows {alphabet = alpha, rows = rows, meta = NONE})
                    end
                  else ignore (readUntilSemicolon ()))
         end

       fun parseDistancesBlock () =
         let
           val triangleRef = ref "LOWER"
           val diagonalRef = ref true
           val ntaxRef : int option ref = ref NONE
           val done = ref false
           fun scanFormat toks =
             (List.app (fn (k, v) =>
                if k = "TRIANGLE" then triangleRef := Ascii.toUpper v else ()) (parseKeyValues toks);
              List.app (fn t =>
                if Ascii.eqIgnoreCase (t, "NODIAGONAL") then diagonalRef := false
                else if Ascii.eqIgnoreCase (t, "DIAGONAL") then diagonalRef := true
                else ()) toks)
           fun scanDims toks =
             List.app (fn (k, v) =>
               if k = "NTAX" then
                 let
                   val parsed =
                     Int.fromString v
                     handle Overflow =>
                       failBio (BioError.Format, "INVALID_NTAX", "NTAX integer overflow in DISTANCES block", NONE)
                 in
                   case parsed of
                     SOME kVal => ntaxRef := SOME kVal
                   | NONE =>
                       failBio (BioError.Format, "INVALID_NTAX", "invalid NTAX '" ^ v ^ "' in DISTANCES block", NONE)
                 end
               else ()) (parseKeyValues toks)
         in
           while not (!done) do
             (case readWord () of
                NONE => failBio (BioError.Format, "UNCLOSED_DISTANCES", "unclosed DISTANCES block", NONE)
              | SOME cmd =>
                  if isEndTok cmd then (expectSemi (); done := true)
                  else if cmd = ";" then ()
                  else if Ascii.eqIgnoreCase (cmd, "DIMENSIONS") then
                    scanDims (readUntilSemicolon ())
                  else if Ascii.eqIgnoreCase (cmd, "FORMAT") then
                    scanFormat (readUntilSemicolon ())
                  else if Ascii.eqIgnoreCase (cmd, "MATRIX") then
                    let
                      val toks = readUntilSemicolon ()
                      val n =
                        case !ntaxRef of
                          SOME k => k
                        | NONE =>
                            if not (List.null (!taxaRef)) then List.length (!taxaRef)
                            else failBio (BioError.Format, "MISSING_NTAX", "DISTANCES block missing NTAX", NONE)
                      val () =
                        if n <= 0 then
                          failBio (BioError.Format, "INVALID_NTAX", "DISTANCES block NTAX must be > 0", NONE)
                        else ()
                      val tri = !triangleRef
                      val diag = !diagonalRef
                      val nInf = IntInf.fromInt n
                      val twoInf = IntInf.fromInt 2
                      val expectedToks =
                        if tri = "LOWER" orelse tri = "UPPER" then
                          if diag then IntInf.+ (nInf, IntInf.div (IntInf.* (nInf, IntInf.+ (nInf, IntInf.fromInt 1)), twoInf))
                          else IntInf.+ (nInf, IntInf.div (IntInf.* (nInf, IntInf.- (nInf, IntInf.fromInt 1)), twoInf))
                        else
                          IntInf.* (nInf, IntInf.+ (nInf, IntInf.fromInt 1))
                      val actualToks = IntInf.fromInt (List.length toks)
                      val () =
                        if IntInf.< (actualToks, expectedToks) then
                          failBio (BioError.Format, "SHORT_DIST_MATRIX",
                                   "truncated DISTANCES MATRIX for NTAX=" ^ Int.toString n, NONE)
                        else if IntInf.> (actualToks, expectedToks) then
                          failBio (BioError.Format, "EXTRA_DIST_TOKENS",
                                   "extra tokens in DISTANCES MATRIX for NTAX=" ^ Int.toString n, NONE)
                        else ()
                      val mat = Array2.array (n, n, 0.0)
                      val labels = Array.array (n, "")
                      fun parseNum tok =
                        case parseRealExact tok of
                          SOME r => r
                        | NONE => failBio (BioError.Format, "INVALID_DIST", "invalid distance value '" ^ tok ^ "'", NONE)
                      fun readRows (rowIdx, ts) =
                        if rowIdx >= n then
                          if List.null ts then ()
                          else failBio (BioError.Format, "EXTRA_DIST_TOKENS", "extra tokens in DISTANCES MATRIX", NONE)
                        else
                          case ts of
                            [] => failBio (BioError.Format, "SHORT_DIST_MATRIX", "truncated DISTANCES MATRIX", NONE)
                          | lab :: rest =>
                              let
                                val () = Array.update (labels, rowIdx, lab)
                                val colsNeeded =
                                  if tri = "LOWER" then (if diag then rowIdx + 1 else rowIdx)
                                  else if tri = "UPPER" then (if diag then n - rowIdx else n - rowIdx - 1)
                                  else n
                                val startCol =
                                  if tri = "LOWER" then 0
                                  else if tri = "UPPER" then (if diag then rowIdx else rowIdx + 1)
                                  else 0
                                fun fillCols (k, curTs) =
                                  if k >= colsNeeded then curTs
                                  else
                                    case curTs of
                                      [] => failBio (BioError.Format, "SHORT_DIST_MATRIX", "truncated row in DISTANCES MATRIX", NONE)
                                    | numTok :: rem =>
                                        let
                                          val colIdx = startCol + k
                                          val v = parseNum numTok
                                        in
                                          Array2.update (mat, rowIdx, colIdx, v);
                                          Array2.update (mat, colIdx, rowIdx, v);
                                          fillCols (k + 1, rem)
                                        end
                                val nextTs = fillCols (0, rest)
                              in
                                readRows (rowIdx + 1, nextTs)
                              end
                      val () = readRows (0, toks)
                      val labVec = Vector.tabulate (n, fn i => Array.sub (labels, i))
                      val () = if List.null (!taxaRef) then taxaRef := Vector.foldr op:: [] labVec else ()
                      val lmat = Tensor.tabulate TensorDtype.f64 ([n, n], fn [i, j] => Array2.sub (mat, i, j) | _ => 0.0)
                    in
                      distRef := SOME {labels = labVec, matrix = lmat}
                    end
                  else ignore (readUntilSemicolon ()))
         end

       val outerDone = ref false
     in
       while not (!outerDone) do
         (case readWord () of
            NONE => outerDone := true
          | SOME ";" => ()
          | SOME tok =>
              if Ascii.eqIgnoreCase (tok, "BEGIN") then
                (case readWord () of
                   NONE => failBio (BioError.Format, "UNEXPECTED_EOF", "expected block name after BEGIN", NONE)
                 | SOME bname =>
                     let val () = expectSemi ()
                     in
                       if Ascii.eqIgnoreCase (bname, "TAXA") then parseTaxaBlock ()
                       else if Ascii.eqIgnoreCase (bname, "TREES") then parseTreesBlock ()
                       else if Ascii.eqIgnoreCase (bname, "CHARACTERS") orelse Ascii.eqIgnoreCase (bname, "DATA") then
                         parseCharactersBlock ()
                       else if Ascii.eqIgnoreCase (bname, "DISTANCES") then parseDistancesBlock ()
                       else skipBlock ()
                     end)
              else
                failBio (BioError.Format, "UNEXPECTED_NEXUS_TOKEN", "expected BEGIN in NEXUS, got '" ^ tok ^ "'", NONE));

       let
         val trees = List.rev (!treesRef)
         val taxaList =
           if not (List.null (!taxaRef)) then !taxaRef
           else
             case trees of
               t :: _ => leafNames t
             | [] =>
                 (case !msaRef of
                    SOME m => Vector.foldr (fn (r : BioMsa.row, acc) => #id r :: acc) [] (BioMsa.rows m)
                  | NONE => [])
       in
         {
           taxa = Vector.fromList taxaList,
           trees = trees,
           characters = !msaRef,
           distances = !distRef
         }
       end
     end)
    handle exn => wrapExn exn

  and leafNames ({root, ...} : tree) : string list =
    let
      val stack = ref [root]
      val acc : string list ref = ref []
    in
      while not (List.null (!stack)) do
        (case !stack of
           Node {name, children = [], ...} :: rest =>
             (stack := rest;
              case name of
                SOME nm => acc := nm :: (!acc)
              | NONE => acc := "" :: (!acc))
         | Node {children, ...} :: rest =>
             stack := children @ rest
         | [] => ());
      List.rev (!acc)
    end

  fun formatNexus ({taxa, trees, characters, distances} : nexus_doc) : string =
    let
      val buf = CharBuf.new 256
      val () = CharBuf.pushString (buf, "#NEXUS\n")
      val nTax = Vector.length taxa
      val () =
        if nTax > 0 then
          (CharBuf.pushString (buf, "BEGIN TAXA;\n");
           CharBuf.pushString (buf, "  DIMENSIONS NTAX=" ^ Int.toString nTax ^ ";\n");
           CharBuf.pushString (buf, "  TAXLABELS");
           Vector.app (fn t => (CharBuf.pushChar (buf, #" "); CharBuf.pushString (buf, formatNewickLabel t))) taxa;
           CharBuf.pushString (buf, ";\nEND;\n"))
        else ()
      val () =
        case characters of
          NONE => ()
        | SOME m =>
            let
              val dt =
                case BioMsa.alphabetOf m of
                  BioSeq.Dna => "DNA"
                | BioSeq.Rna => "RNA"
                | BioSeq.Protein => "PROTEIN"
                | BioSeq.Custom => "STANDARD"
            in
              CharBuf.pushString (buf, "BEGIN CHARACTERS;\n");
              CharBuf.pushString (buf, "  DIMENSIONS NTAX=" ^ Int.toString (BioMsa.rowCount m) ^
                                  " NCHAR=" ^ Int.toString (BioMsa.columnCount m) ^ ";\n");
              CharBuf.pushString (buf, "  FORMAT DATATYPE=" ^ dt ^ " GAP=-;\n");
              CharBuf.pushString (buf, "  MATRIX\n");
              Vector.app (fn (r : BioMsa.row) =>
                (CharBuf.pushString (buf, "    " ^ formatNewickLabel (#id r) ^ " " ^
                                     BioSeq.toString (#aligned r) ^ "\n"))) (BioMsa.rows m);
              CharBuf.pushString (buf, "  ;\nEND;\n")
            end
      val () =
        case distances of
          NONE => ()
        | SOME {labels, matrix} =>
            let
              val n = Vector.length labels
              val i = ref 0
            in
              CharBuf.pushString (buf, "BEGIN DISTANCES;\n");
              CharBuf.pushString (buf, "  DIMENSIONS NTAX=" ^ Int.toString n ^ ";\n");
              CharBuf.pushString (buf, "  FORMAT TRIANGLE=BOTH DIAGONAL;\n");
              CharBuf.pushString (buf, "  MATRIX\n");
              while !i < n do
                let
                  val j = ref 0
                in
                  CharBuf.pushString (buf, "    " ^ formatNewickLabel (Vector.sub (labels, !i)));
                  while !j < n do
                    (CharBuf.pushChar (buf, #" ");
                     CharBuf.pushString (buf, formatRealPrec (6, Tensor.get (matrix, [!i, !j])));
                     j := !j + 1);
                  CharBuf.pushChar (buf, #"\n");
                  i := !i + 1
                end;
              CharBuf.pushString (buf, "  ;\nEND;\n")
            end
      val () =
        if not (List.null trees) then
          (CharBuf.pushString (buf, "BEGIN TREES;\n");
           let
             fun emitTree (idx, t : tree) =
               let
                 val tname = case #name t of SOME s => s | NONE => "tree_" ^ Int.toString idx
                 val tag = if #rooted t then "[&R] " else "[&U] "
               in
                 CharBuf.pushString (buf, "  TREE " ^ formatNewickLabel tname ^ " = " ^
                                     tag ^ formatNewick {includeMeta = true, precision = 6} t ^ "\n")
               end
             val _ = List.foldl (fn (t, idx) => (emitTree (idx, t); idx + 1)) 1 trees
           in
             CharBuf.pushString (buf, "END;\n")
           end)
        else ()
    in
      CharBuf.toString buf
    end
    handle exn => wrapExn exn

  (* ---- Basic Tree Queries ---- *)

  fun nodeCount ({root, ...} : tree) : int =
    let
      val stack = ref [root]
      val cnt = ref 0
    in
      while not (List.null (!stack)) do
        (case !stack of
           Node {children, ...} :: rest =>
             (cnt := !cnt + 1;
              stack := children @ rest)
         | [] => ());
      !cnt
    end

  fun totalBranchLength ({root, ...} : tree) : real =
    let
      val stack = ref [root]
      val sum = ref 0.0
    in
      while not (List.null (!stack)) do
        (case !stack of
           Node {branchLength, children, ...} :: rest =>
             (case branchLength of
                SOME len => sum := !sum + len
              | NONE => ();
              stack := children @ rest)
         | [] => ());
      !sum
    end

  (* ---- O(1) Euler-Tour RMQ LCA ---- *)

  fun buildLca (t as {root, ...} : tree) : lca_index =
    let
      val n = nodeCount t
      val nodeIdsArr = Array.array (n, 0)
      val eulerLen = if n <= 0 then 0 else 2 * n - 1
      val eulerNodeArr = Array.array (eulerLen, 0)
      val eulerDepthArr = Array.array (eulerLen, 0)
      val firstOccArr = Array.array (n, 0)
      val leafMapRef : int StringMap.map ref = ref StringMap.empty
      val nextIdx = ref 0
      val tourPos = ref 0

      (* Iterative Euler tour using explicit stack of (internalIdx, depth, remainingChildren) *)
      fun allocSlot (Node {id, name, children, ...}) : int =
        let
          val u = !nextIdx
          val () = nextIdx := u + 1
          val () = Array.update (nodeIdsArr, u, id)
          val () =
            case (children, name) of
              ([], SOME nm) => leafMapRef := StringMap.insert (!leafMapRef, nm, u)
            | _ => ()
        in
          u
        end

      val rootU = allocSlot root
      val Node {children = rootKids, ...} = root
      val stack : (int * int * node list) list ref = ref [(rootU, 0, rootKids)]
      val () =
        if eulerLen > 0 then
          (Array.update (eulerNodeArr, 0, rootU);
           Array.update (eulerDepthArr, 0, 0);
           Array.update (firstOccArr, rootU, 0);
           tourPos := 1)
        else ()
    in
      while not (List.null (!stack)) do
        (case !stack of
           (u, d, []) :: [] => stack := []
         | (u, d, []) :: (p, pd, pRem) :: rest =>
             (Array.update (eulerNodeArr, !tourPos, p);
              Array.update (eulerDepthArr, !tourPos, pd);
              tourPos := !tourPos + 1;
              stack := (p, pd, pRem) :: rest)
         | (u, d, (c as Node {children = cKids, ...}) :: cRem) :: rest =>
             let
               val cu = allocSlot c
               val cd = d + 1
             in
               Array.update (firstOccArr, cu, !tourPos);
               Array.update (eulerNodeArr, !tourPos, cu);
               Array.update (eulerDepthArr, !tourPos, cd);
               tourPos := !tourPos + 1;
               stack := (cu, cd, cKids) :: (u, d, cRem) :: rest
             end
         | [] => ());

      let
        val m = !tourPos
        val log2Arr = Array.array (m + 1, 0)
        val i = ref 2
        val () =
          while !i <= m do
            (Array.update (log2Arr, !i, Array.sub (log2Arr, !i div 2) + 1);
             i := !i + 1)
        val maxK = if m <= 1 then 1 else Array.sub (log2Arr, m) + 1
        val sparseList : int vector list ref = ref []
        val row0 = Vector.tabulate (m, fn j => j)
        val () = sparseList := [row0]

        fun minIdx (a : int, b : int) : int =
          if Array.sub (eulerDepthArr, a) <= Array.sub (eulerDepthArr, b) then a else b

        val k = ref 1
        val prevRow = ref row0
      in
        while !k < maxK do
          let
            val half = Word.toInt (Word.<< (0w1, Word.fromInt (!k - 1)))
            val rowLen = m - 2 * half + 1
          in
            if rowLen <= 0 then k := maxK
            else
              let
                val p = !prevRow
                val curRow = Vector.tabulate (rowLen, fn j => minIdx (Vector.sub (p, j), Vector.sub (p, j + half)))
              in
                sparseList := curRow :: (!sparseList);
                prevRow := curRow;
                k := !k + 1
              end
          end;
        {
          nodeIds = Array.vector nodeIdsArr,
          leafMap = !leafMapRef,
          eulerNode = Vector.tabulate (m, fn j => Array.sub (eulerNodeArr, j)),
          eulerDepth = Vector.tabulate (m, fn j => Array.sub (eulerDepthArr, j)),
          firstOcc = Array.vector firstOccArr,
          sparse = Vector.fromList (List.rev (!sparseList)),
          log2 = Array.vector log2Arr
        }
      end
    end

  fun lcaBySlot (idx : lca_index, u : int, v : int) : int =
    let
      val fA = Vector.sub (#firstOcc idx, u)
      val fB = Vector.sub (#firstOcc idx, v)
      val (l, r) = if fA <= fB then (fA, fB) else (fB, fA)
      val span = r - l + 1
      val k = Vector.sub (#log2 idx, span)
      val step = Word.toInt (Word.<< (0w1, Word.fromInt k))
      val row = Vector.sub (#sparse idx, k)
      val i1 = Vector.sub (row, l)
      val i2 = Vector.sub (row, r - step + 1)
      val bestTourIdx =
        if Vector.sub (#eulerDepth idx, i1) <= Vector.sub (#eulerDepth idx, i2) then i1 else i2
    in
      Vector.sub (#eulerNode idx, bestTourIdx)
    end

  fun lcaInternal (idx : lca_index, leafA : string, leafB : string) : int =
    let
      val u =
        case StringMap.find (#leafMap idx, leafA) of
          SOME x => x
        | NONE => failBio (BioError.InvalidArgument, "UNKNOWN_LEAF", "leaf '" ^ leafA ^ "' not found in tree", NONE)
      val v =
        case StringMap.find (#leafMap idx, leafB) of
          SOME x => x
        | NONE => failBio (BioError.InvalidArgument, "UNKNOWN_LEAF", "leaf '" ^ leafB ^ "' not found in tree", NONE)
    in
      lcaBySlot (idx, u, v)
    end

  fun lca (idx : lca_index, leafA : string, leafB : string) : int =
    let
      val internalU = lcaInternal (idx, leafA, leafB)
    in
      Vector.sub (#nodeIds idx, internalU)
    end
    handle exn => wrapExn exn

  (* ---- Patristic Distances ---- *)

  fun computeDistFromRoot (t as {root, ...} : tree, n : int) : real vector * lca_index =
    let
      val lcaIdx = buildLca t
      (* Build id -> internal index or traverse in same pre-order *)
      val distArr = Array.array (n, 0.0)
      val nextIdx = ref 0
      val stack : (node * real) list ref = ref [(root, 0.0)]
    in
      while not (List.null (!stack)) do
        (case !stack of
           (Node {branchLength, children, ...}, pDist) :: rest =>
             let
               val u = !nextIdx
               val () = nextIdx := u + 1
               val d = if u = 0 then 0.0 else pDist + Option.getOpt (branchLength, 0.0)
               val () = Array.update (distArr, u, d)
               val childPairs = List.map (fn c => (c, d)) children
             in
               stack := childPairs @ rest
             end
         | [] => ());
      (Array.vector distArr, lcaIdx)
    end

  fun patristicDistance (t : tree, leafA : string, leafB : string) : real =
    let
      val n = nodeCount t
      val (distVec, idx) = computeDistFromRoot (t, n)
      val u =
        case StringMap.find (#leafMap idx, leafA) of
          SOME x => x
        | NONE => failBio (BioError.InvalidArgument, "UNKNOWN_LEAF", "leaf '" ^ leafA ^ "' not found in tree", NONE)
      val v =
        case StringMap.find (#leafMap idx, leafB) of
          SOME x => x
        | NONE => failBio (BioError.InvalidArgument, "UNKNOWN_LEAF", "leaf '" ^ leafB ^ "' not found in tree", NONE)
      val w = lcaBySlot (idx, u, v)
    in
      Vector.sub (distVec, u) + Vector.sub (distVec, v) - 2.0 * Vector.sub (distVec, w)
    end
    handle exn => wrapExn exn

  fun patristicMatrix (t : tree) : {labels : string vector, matrix : Tensor.f64} =
    let
      val leaves = leafNames t
      val labVec = Vector.fromList leaves
      val m = Vector.length labVec
      val n = nodeCount t
      val (distVec, idx) = computeDistFromRoot (t, n)
      val tipNodes =
        Vector.map (fn nm =>
          case StringMap.find (#leafMap idx, nm) of
            SOME x => x
          | NONE => failBio (BioError.InvalidArgument, "UNKNOWN_LEAF", "leaf '" ^ nm ^ "' not found", NONE)) labVec
      val matArr = Array2.array (m, m, 0.0)
      fun fillI i =
        if i >= m then ()
        else
          let
            val u = Vector.sub (tipNodes, i)
            val du = Vector.sub (distVec, u)
            fun fillJ j =
              if j >= m then ()
              else
                let
                  val v = Vector.sub (tipNodes, j)
                  val w = lcaBySlot (idx, u, v)
                  val d0 = du + Vector.sub (distVec, v) - 2.0 * Vector.sub (distVec, w)
                  val d = if d0 < 0.0 then 0.0 else d0
                in
                  Array2.update (matArr, i, j, d);
                  Array2.update (matArr, j, i, d);
                  fillJ (j + 1)
                end
          in
            fillJ (i + 1);
            fillI (i + 1)
          end
      val () = fillI 0
      val mat = Tensor.tabulate TensorDtype.f64 ([m, m], fn [i, j] => Array2.sub (matArr, i, j) | _ => 0.0)
    in
      {labels = labVec, matrix = mat}
    end
    handle exn => wrapExn exn

  (* ---- Unrooted Graph Representation for Rooting ---- *)

  type edge_info = {
    to : int,
    len : real option
  }

  fun sumOptLen (NONE, NONE) = NONE
    | sumOptLen (a, b) = SOME (Option.getOpt (a, 0.0) + Option.getOpt (b, 0.0))

  (* Build adjacency over nodes 0..n-1, suppressing degree-2 root if present *)
  fun toUnrootedAdj (t as {root, ...} : tree) : {
    n : int,
    names : string option array,
    supports : real option array,
    metas : node_meta array,
    adj : edge_info list array,
    active : bool array,
    leafIdxMap : int StringMap.map
  } =
    let
      val n = nodeCount t
      val names = Array.array (n, NONE : string option)
      val supports = Array.array (n, NONE : real option)
      val metas = Array.array (n, [] : node_meta)
      val adj = Array.array (n, [] : edge_info list)
      val active = Array.array (n, true)
      val leafMapRef = ref StringMap.empty
      val nextIdx = ref 0

      fun allocNode (Node {name, support, meta, children, ...}) : int =
        let
          val u = !nextIdx
          val () = nextIdx := u + 1
          val () = Array.update (names, u, name)
          val () = Array.update (supports, u, support)
          val () = Array.update (metas, u, meta)
          val () =
            case (children, name) of
              ([], SOME nm) => leafMapRef := StringMap.insert (!leafMapRef, nm, u)
            | _ => ()
        in
          u
        end

      val rootU = allocNode root
      val Node {children = rootKids, ...} = root
      val stack : (int * node list) list ref = ref [(rootU, rootKids)]
      val () =
        while not (List.null (!stack)) do
          (case !stack of
             (_, []) :: rest => stack := rest
           | (u, (c as Node {branchLength, children = cKids, ...}) :: cRem) :: rest =>
               let
                 val v = allocNode c
                 val () = Array.update (adj, u, {to = v, len = branchLength} :: Array.sub (adj, u))
                 val () = Array.update (adj, v, {to = u, len = branchLength} :: Array.sub (adj, v))
               in
                 stack := (v, cKids) :: (u, cRem) :: rest
               end
           | [] => ())

      (* Suppress degree-2 root if n >= 3 *)
      val () =
        if n >= 3 then
          case Array.sub (adj, rootU) of
            [{to = a, len = la}, {to = b, len = lb}] =>
              let
                val combined = sumOptLen (la, lb)
                fun replaceNeighbor (oldTo, newTo, lst) =
                  List.map (fn (e : edge_info) =>
                    if #to e = oldTo then {to = newTo, len = combined} else e) lst
              in
                Array.update (active, rootU, false);
                Array.update (adj, rootU, []);
                Array.update (adj, a, replaceNeighbor (rootU, b, Array.sub (adj, a)));
                Array.update (adj, b, replaceNeighbor (rootU, a, Array.sub (adj, b)))
              end
          | _ => ()
        else ()
    in
      {
        n = n,
        names = names,
        supports = supports,
        metas = metas,
        adj = adj,
        active = active,
        leafIdxMap = !leafMapRef
      }
    end

  fun buildRootedFromSplitEdge (
    names : string option array,
    supports : real option array,
    metas : node_meta array,
    adj : edge_info list array,
    u : int,
    v : int,
    lenToU : real option,
    lenToV : real option,
    treeName : string option
  ) : tree =
    let
      (* Iterative post-order construction of subtree from edge (parent -> cur) *)
      datatype bframe =
          BVisit of int * int * real option
        | BFinish of int * real option * int
      fun buildSubtree (startNode : int, blockNeighbor : int, rootBranchLen : real option) : node =
        let
          val work = ref [BVisit (startNode, blockNeighbor, rootBranchLen)]
          val res : node list ref = ref []
          fun popN (0, acc, xs) = (acc, xs)
            | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
            | popN (_, _, []) = raise Subscript
        in
          while not (List.null (!work)) do
            (case !work of
               BVisit (cur, par, blen) :: rest =>
                 let
                   val nbrs = List.filter (fn (e : edge_info) => #to e <> par) (Array.sub (adj, cur))
                   val f = BFinish (cur, blen, List.length nbrs)
                 in
                   work := List.foldr (fn (e : edge_info, acc) =>
                     BVisit (#to e, cur, #len e) :: acc) (f :: rest) nbrs
                 end
             | BFinish (cur, blen, nKids) :: rest =>
                 let
                   val (kids, rem) = popN (nKids, [], !res)
                   val nd = Node {
                     id = 0,
                     name = Array.sub (names, cur),
                     branchLength = blen,
                     support = Array.sub (supports, cur),
                     meta = Array.sub (metas, cur),
                     children = kids
                   }
                 in
                   work := rest;
                   res := nd :: rem
                 end
             | [] => ());
          hd (!res)
        end

      val leftChild = buildSubtree (u, v, lenToU)
      val rightChild = buildSubtree (v, u, lenToV)
      val newRoot = Node {
        id = 0,
        name = NONE,
        branchLength = NONE,
        support = NONE,
        meta = [],
        children = [leftChild, rightChild]
      }
    in
      {name = treeName, rooted = true, root = reassignIds newRoot}
    end

  fun rerootOutgroup (t : tree, outgroupLeaf : string) : tree =
    let
      val {n, names, supports, metas, adj, leafIdxMap, ...} = toUnrootedAdj t
      val ogU =
        case StringMap.find (leafIdxMap, outgroupLeaf) of
          SOME u => u
        | NONE => failBio (BioError.InvalidArgument, "UNKNOWN_OUTGROUP",
                           "outgroup leaf '" ^ outgroupLeaf ^ "' not found in tree", NONE)
    in
      if n <= 1 then {name = #name t, rooted = true, root = reassignIds (#root t)}
      else
        case Array.sub (adj, ogU) of
          [{to = nbr, len = edgeLen}] =>
            let
              val (lenA, lenB) =
                case edgeLen of
                  NONE => (NONE, NONE)
                | SOME l => (SOME (l * 0.5), SOME (l * 0.5))
            in
              buildRootedFromSplitEdge (names, supports, metas, adj, ogU, nbr, lenA, lenB, #name t)
            end
        | _ => failBio (BioError.Format, "NOT_A_LEAF", "outgroup '" ^ outgroupLeaf ^ "' is not a leaf", NONE)
    end
    handle exn => wrapExn exn

  fun rerootMidpoint (t : tree) : tree =
    let
      val {n, names, supports, metas, adj, active, ...} = toUnrootedAdj t
      (* Find any active node to start *)
      fun findStart i =
        if i >= n then NONE
        else if Array.sub (active, i) then SOME i
        else findStart (i + 1)
    in
      if n <= 1 then {name = #name t, rooted = true, root = reassignIds (#root t)}
      else
        case findStart 0 of
          NONE => {name = #name t, rooted = true, root = reassignIds (#root t)}
        | SOME startU =>
            let
              (* BFS returning (farthestNode, distArr, hopsArr, parentArr, parentEdgeLenArr) *)
              fun farthestFrom (src : int) =
                let
                  val dist = Array.array (n, ~1.0)
                  val hops = Array.array (n, ~1)
                  val par = Array.array (n, ~1)
                  val parLen = Array.array (n, NONE : real option)
                  val q = ref [src]
                  val bestU = ref src
                  val bestD = ref 0.0
                  val bestH = ref 0
                in
                  Array.update (dist, src, 0.0);
                  Array.update (hops, src, 0);
                  while not (List.null (!q)) do
                    (case !q of
                       u :: rest =>
                         (q := rest;
                          let
                            val du = Array.sub (dist, u)
                            val hu = Array.sub (hops, u)
                          in
                            if du > !bestD orelse (Real.== (du, !bestD) andalso hu > !bestH) then
                              (bestU := u; bestD := du; bestH := hu)
                            else ();
                            List.app (fn (e : edge_info) =>
                              let val v = #to e
                              in
                                if Array.sub (hops, v) < 0 then
                                  let
                                    val w = Option.getOpt (#len e, 0.0)
                                    val dv = du + w
                                    val hv = hu + 1
                                  in
                                    Array.update (dist, v, dv);
                                    Array.update (hops, v, hv);
                                    Array.update (par, v, u);
                                    Array.update (parLen, v, #len e);
                                    q := v :: (!q)
                                  end
                                else ()
                              end) (Array.sub (adj, u))
                          end)
                     | [] => ());
                  (!bestU, dist, hops, par, parLen)
                end

              val (endA, _, _, _, _) = farthestFrom startU
              val (endB, distA, hopsA, parA, parLenA) = farthestFrom endA
              val totalLen = Array.sub (distA, endB)
              val totalHops = Array.sub (hopsA, endB)
            in
              if endA = endB then
                {name = #name t, rooted = true, root = reassignIds (#root t)}
              else if totalLen <= 0.0 then
                (* Zero-length fallback: split middle hop edge *)
                let
                  val targetHop = (totalHops + 1) div 2
                  fun walkHop cur =
                    let val p = Array.sub (parA, cur)
                    in
                      if p < 0 then (cur, startU, NONE)
                      else if Array.sub (hopsA, cur) = targetHop then (p, cur, Array.sub (parLenA, cur))
                      else walkHop p
                    end
                  val (u, v, eLen) = walkHop endB
                  val half = Option.map (fn x => x * 0.5) eLen
                in
                  buildRootedFromSplitEdge (names, supports, metas, adj, u, v, half, half, #name t)
                end
              else
                let
                  val halfDist = totalLen * 0.5
                  fun findEdge cur =
                    let
                      val p = Array.sub (parA, cur)
                      val dCur = Array.sub (distA, cur)
                      val dPar = Array.sub (distA, p)
                    in
                      if dPar <= halfDist orelse Array.sub (parA, p) < 0 then
                        let
                          val eLenOpt = Array.sub (parLenA, cur)
                          val toP = halfDist - dPar
                          val toCur = dCur - halfDist
                          val lP = if toP < 0.0 then 0.0 else toP
                          val lC = if toCur < 0.0 then 0.0 else toCur
                        in
                          (p, cur,
                           case eLenOpt of NONE => (NONE, NONE) | SOME _ => (SOME lP, SOME lC))
                        end
                      else
                        findEdge p
                    end
                  val (u, v, (lenU, lenV)) = findEdge endB
                in
                  buildRootedFromSplitEdge (names, supports, metas, adj, u, v, lenU, lenV, #name t)
                end
            end
    end
    handle exn => wrapExn exn

  (* ---- Pruning, Clade Extraction & Ladderization ---- *)

  fun pruneLeaves (t as {name, rooted, root} : tree, keepLeaves : string list) : tree =
    let
      val allLeaves =
        List.foldl (fn (s, acc) => StringSet.add (acc, s)) StringSet.empty (leafNames t)
      val keepSet =
        List.foldl (fn (s, acc) =>
          if StringSet.member (allLeaves, s) then StringSet.add (acc, s)
          else failBio (BioError.InvalidArgument, "UNKNOWN_LEAF",
                        "pruneLeaves: leaf '" ^ s ^ "' not found in tree", NONE))
          StringSet.empty keepLeaves
      val () =
        if StringSet.size keepSet = 0 then
          failBio (BioError.InvalidArgument, "EMPTY_PRUNE", "pruneLeaves requires at least one kept leaf", NONE)
        else ()

      datatype pframe =
          PVisit of node
        | PBuild of {
            name : string option,
            branchLength : real option,
            support : real option,
            meta : node_meta,
            nChildren : int
          }
      val work = ref [PVisit root]
      val res : (node option) list ref = ref []
      fun popN (0, acc, xs) = (acc, xs)
        | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
        | popN (_, _, []) = raise Subscript
    in
      while not (List.null (!work)) do
        (case !work of
           PVisit (Node {name, branchLength, support, meta, children, ...}) :: rest =>
             (case children of
                [] =>
                  let
                    val kept =
                      case name of
                        SOME nm =>
                          if StringSet.member (keepSet, nm) then
                            SOME (Node {id = 0, name = name, branchLength = branchLength,
                                        support = support, meta = meta, children = []})
                          else NONE
                      | NONE => NONE
                  in
                    work := rest;
                    res := kept :: (!res)
                  end
              | _ =>
                  let
                    val f = PBuild {
                      name = name, branchLength = branchLength,
                      support = support, meta = meta, nChildren = List.length children
                    }
                  in
                    work := List.foldr (fn (c, acc) => PVisit c :: acc) (f :: rest) children
                  end)
         | PBuild {name = ndName, branchLength, support, meta, nChildren} :: rest =>
             let
               val (rawKids, rem) = popN (nChildren, [], !res)
               val keptKids = List.mapPartial (fn x => x) rawKids
               val outOpt =
                 case keptKids of
                   [] => NONE
                 | [Node {id, name = cname, branchLength = clen, support = csup, meta = cmeta, children = ckids}] =>
                     SOME (Node {
                       id = id,
                       name = cname,
                       branchLength = sumOptLen (branchLength, clen),
                       support = csup,
                       meta = cmeta,
                       children = ckids
                     })
                 | _ =>
                     SOME (Node {
                       id = 0, name = ndName, branchLength = branchLength,
                       support = support, meta = meta, children = keptKids
                     })
             in
               work := rest;
               res := outOpt :: rem
             end
         | [] => ());
      case !res of
        [SOME (Node {name = rn, support = rsup, meta = rmeta, children = rkids, ...})] =>
          let
            val cleanRoot = Node {
              id = 0, name = rn, branchLength = NONE,
              support = rsup, meta = rmeta, children = rkids
            }
          in
            {name = name, rooted = rooted, root = reassignIds cleanRoot}
          end
      | _ => failBio (BioError.InvalidArgument, "EMPTY_PRUNE", "no leaves remained after pruning", NONE)
    end
    handle exn => wrapExn exn

  fun extractClade ({name, root, ...} : tree, nodeId : int) : tree =
    let
      val stack = ref [root]
      val found : node option ref = ref NONE
    in
      while not (List.null (!stack)) andalso not (Option.isSome (!found)) do
        (case !stack of
           (nd as Node {id, children, ...}) :: rest =>
             if id = nodeId then found := SOME nd
             else stack := children @ rest
         | [] => ());
      case !found of
        NONE => failBio (BioError.InvalidArgument, "UNKNOWN_NODE_ID",
                         "node id " ^ Int.toString nodeId ^ " not found in tree", NONE)
      | SOME (Node {name = rn, support, meta, children, ...}) =>
          let
            val newRoot = Node {
              id = 0, name = rn, branchLength = NONE,
              support = support, meta = meta, children = children
            }
          in
            {name = name, rooted = true, root = reassignIds newRoot}
          end
    end
    handle exn => wrapExn exn

  fun ladderize {ascending : bool} ({name, rooted, root} : tree) : tree =
    let
      datatype lframe =
          LVisit of node
        | LBuild of {
            name : string option,
            branchLength : real option,
            support : real option,
            meta : node_meta,
            nChildren : int
          }
      val work = ref [LVisit root]
      val res : (node * int) list ref = ref []
      fun popN (0, acc, xs) = (acc, xs)
        | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
        | popN (_, _, []) = raise Subscript
      fun cmpCount ((_, ca), (_, cb)) =
        if ascending then Int.compare (ca, cb) else Int.compare (cb, ca)
    in
      while not (List.null (!work)) do
        (case !work of
           LVisit (Node {name = ndName, branchLength, support, meta, children, ...}) :: rest =>
             (case children of
                [] =>
                  (work := rest;
                   res := (Node {id = 0, name = ndName, branchLength = branchLength,
                                 support = support, meta = meta, children = []}, 1) :: (!res))
              | _ =>
                  let
                    val f = LBuild {
                      name = ndName, branchLength = branchLength,
                      support = support, meta = meta, nChildren = List.length children
                    }
                  in
                    work := List.foldr (fn (c, acc) => LVisit c :: acc) (f :: rest) children
                  end)
         | LBuild {name = ndName, branchLength, support, meta, nChildren} :: rest =>
             let
               val (kidsPairs, rem) = popN (nChildren, [], !res)
               val sorted = ListSort.sort cmpCount kidsPairs
               val totalLeaves = List.foldl (fn ((_, c), acc) => acc + c) 0 sorted
               val nd = Node {
                 id = 0, name = ndName, branchLength = branchLength,
                 support = support, meta = meta, children = List.map #1 sorted
               }
             in
               work := rest;
               res := (nd, totalLeaves) :: rem
             end
         | [] => ());
      case !res of
        [(r, _)] => {name = name, rooted = rooted, root = reassignIds r}
      | _ => {name = name, rooted = rooted, root = root}
    end
    handle exn => wrapExn exn

  (* ---- Splits, Robinson-Foulds & Consensus ---- *)

  fun canonicalTaxa (t : tree) : string vector * int StringMap.map =
    let
      val raw = leafNames t
      val sorted = ListSort.sort String.compare raw
      val dedup =
        List.foldr (fn (s, acc) =>
          case acc of
            h :: _ => if h = s then acc else s :: acc
          | [] => [s]) [] sorted
      val () =
        if List.length dedup <> List.length raw then
          failBio (BioError.InvalidArgument, "DUPLICATE_LEAF_NAME",
                   "duplicate leaf names in tree", NONE)
        else ()
      val vec = Vector.fromList dedup
      val mp = Vector.foldli (fn (i, s, m) => StringMap.insert (m, s, i)) StringMap.empty vec
    in
      (vec, mp)
    end

  fun boolVecKey (v : bool vector) : string =
    CharVector.tabulate (Vector.length v, fn i => if Vector.sub (v, i) then #"1" else #"0")

  fun countTrue (v : bool vector) : int =
    Vector.foldl (fn (b, acc) => if b then acc + 1 else acc) 0 v

  (* Extract canonical unrooted bipartitions (sideA[0] = true) merging degree-2 root branches *)
  fun unrootedBipartitions (taxaVec : string vector, taxonIdx : int StringMap.map, {root, ...} : tree)
      : {key : string, sideA : bool vector, countA : int, branchLength : real option} list =
    let
      val nTax = Vector.length taxaVec
      datatype sframe =
          SVisit of node * bool
        | SBuild of {
            branchLength : real option,
            isRoot : bool,
            nChildren : int
          }
      val work = ref [SVisit (root, true)]
      val res : int list list ref = ref []
      val rawSplits : (bool vector * real option) list ref = ref []

      fun popN (0, acc, xs) = (acc, xs)
        | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
        | popN (_, _, []) = raise Subscript
    in
      if nTax <= 1 then []
      else
        (while not (List.null (!work)) do
           (case !work of
              SVisit (Node {name, branchLength, children, ...}, isRoot) :: rest =>
                (case children of
                   [] =>
                     let
                       val idx =
                         case name of
                           SOME nm =>
                             (case StringMap.find (taxonIdx, nm) of
                                SOME i => i
                              | NONE => failBio (BioError.InvalidArgument, "UNKNOWN_LEAF",
                                                 "leaf '" ^ nm ^ "' missing from taxon map", NONE))
                         | NONE => failBio (BioError.InvalidArgument, "UNNAMED_LEAF", "unnamed leaf", NONE)
                       val () =
                         if not isRoot then
                           let
                             val bv = Vector.tabulate (nTax, fn j => j = idx)
                           in
                             rawSplits := (bv, branchLength) :: (!rawSplits)
                           end
                         else ()
                     in
                       work := rest;
                       res := [idx] :: (!res)
                     end
                 | _ =>
                     let
                       val f = SBuild {
                         branchLength = branchLength,
                         isRoot = isRoot,
                         nChildren = List.length children
                       }
                     in
                       work := List.foldr (fn (c, acc) => SVisit (c, false) :: acc) (f :: rest) children
                     end)
            | SBuild {branchLength, isRoot, nChildren} :: rest =>
                let
                  val (kidSets, rem) = popN (nChildren, [], !res)
                  val merged = List.concat kidSets
                  val () =
                    if not isRoot then
                      let
                        val arr = Array.array (nTax, false)
                        val () = List.app (fn j => Array.update (arr, j, true)) merged
                      in
                        rawSplits := (Array.vector arr, branchLength) :: (!rawSplits)
                      end
                    else ()
                in
                  work := rest;
                  res := merged :: rem
                end
            | [] => ());

         (* Canonicalize each split so sideA[0] = true and merge duplicates (e.g. across degree-2 root) *)
         let
           val mapRef : {sideA : bool vector, countA : int, branchLength : real option} StringMap.map ref =
             ref StringMap.empty
           fun addRaw (bv : bool vector, blen : real option) =
             let
               val flip = not (Vector.sub (bv, 0))
               val canon = if flip then Vector.map not bv else bv
               val cnt = countTrue canon
             in
               if cnt = 0 orelse cnt = nTax then ()
               else
                 let
                   val k = boolVecKey canon
                 in
                   case StringMap.find (!mapRef, k) of
                     NONE =>
                       mapRef := StringMap.insert (!mapRef, k, {
                         sideA = canon,
                         countA = cnt,
                         branchLength = blen
                       })
                   | SOME prev =>
                       mapRef := StringMap.insert (!mapRef, k, {
                         sideA = #sideA prev,
                         countA = #countA prev,
                         branchLength = sumOptLen (#branchLength prev, blen)
                       })
                 end
             end
         in
           List.app addRaw (!rawSplits);
           StringMap.foldli (fn (k, v, acc) =>
             {key = k, sideA = #sideA v, countA = #countA v, branchLength = #branchLength v} :: acc)
             [] (!mapRef)
         end)
    end

  fun splits (t : tree) : split list =
    let
      val (taxaVec, taxonIdx) = canonicalTaxa t
      val nTax = Vector.length taxaVec
    in
      if nTax <= 1 then []
      else if not (#rooted t) then
        List.map (fn s => {taxa = taxaVec, sideA = #sideA s, branchLength = #branchLength s})
                 (unrootedBipartitions (taxaVec, taxonIdx, t))
      else
        (* Rooted: return clades descending from non-root nodes *)
        let
          datatype rframe =
              RVisit of node * bool
            | RBuild of {branchLength : real option, isRoot : bool, nChildren : int}
          val work = ref [RVisit (#root t, true)]
          val res : int list list ref = ref []
          val accSplits : split list ref = ref []
          fun popN (0, acc, xs) = (acc, xs)
            | popN (k, acc, x :: xs) = popN (k - 1, x :: acc, xs)
            | popN (_, _, []) = raise Subscript
        in
          while not (List.null (!work)) do
            (case !work of
               RVisit (Node {name, branchLength, children, ...}, isRoot) :: rest =>
                 (case children of
                    [] =>
                      let
                        val idx = valOf (StringMap.find (taxonIdx, valOf name))
                        val () =
                          if not isRoot then
                            accSplits := {
                              taxa = taxaVec,
                              sideA = Vector.tabulate (nTax, fn j => j = idx),
                              branchLength = branchLength
                            } :: (!accSplits)
                          else ()
                      in
                        work := rest;
                        res := [idx] :: (!res)
                      end
                  | _ =>
                      let
                        val f = RBuild {
                          branchLength = branchLength,
                          isRoot = isRoot,
                          nChildren = List.length children
                        }
                      in
                        work := List.foldr (fn (c, acc) => RVisit (c, false) :: acc) (f :: rest) children
                      end)
             | RBuild {branchLength, isRoot, nChildren} :: rest =>
                 let
                   val (kidSets, rem) = popN (nChildren, [], !res)
                   val merged = List.concat kidSets
                   val () =
                     if not isRoot then
                       let
                         val arr = Array.array (nTax, false)
                         val () = List.app (fn j => Array.update (arr, j, true)) merged
                       in
                         accSplits := {
                           taxa = taxaVec,
                           sideA = Array.vector arr,
                           branchLength = branchLength
                         } :: (!accSplits)
                       end
                     else ()
                 in
                   work := rest;
                   res := merged :: rem
                 end
             | [] => ());
          List.rev (!accSplits)
        end
    end
    handle exn => wrapExn exn

  fun robinsonFoulds (t1 : tree, t2 : tree) : rf_distance =
    let
      val (taxa1, map1) = canonicalTaxa t1
      val (taxa2, _) = canonicalTaxa t2
      val n1 = Vector.length taxa1
      val n2 = Vector.length taxa2
      val () =
        if n1 <> n2 then
          failBio (BioError.InvalidArgument, "LEAF_SET_MISMATCH",
                   "robinsonFoulds requires identical leaf sets", NONE)
        else
          let
            fun checkEq i =
              if i >= n1 then ()
              else if Vector.sub (taxa1, i) = Vector.sub (taxa2, i) then checkEq (i + 1)
              else failBio (BioError.InvalidArgument, "LEAF_SET_MISMATCH",
                            "robinsonFoulds requires identical leaf sets", NONE)
          in
            checkEq 0
          end
      val sp1 = unrootedBipartitions (taxa1, map1, t1)
      val sp2 = unrootedBipartitions (taxa1, map1, t2)

      fun isNonTrivial (cnt : int) : bool = cnt > 1 andalso cnt < n1 - 1

      val m1 = List.foldl (fn (s, m) => StringMap.insert (m, #key s, s)) StringMap.empty sp1
      val m2 = List.foldl (fn (s, m) => StringMap.insert (m, #key s, s)) StringMap.empty sp2

      val rfOnly1 =
        List.foldl (fn (s, acc) =>
          if isNonTrivial (#countA s) andalso not (StringMap.member (m2, #key s)) then acc + 1 else acc) 0 sp1
      val rfOnly2 =
        List.foldl (fn (s, acc) =>
          if isNonTrivial (#countA s) andalso not (StringMap.member (m1, #key s)) then acc + 1 else acc) 0 sp2
      val rf = rfOnly1 + rfOnly2
      val maxRf = if n1 <= 3 then 0 else 2 * (n1 - 3)
      val normRf = if maxRf = 0 then 0.0 else Real.fromInt rf / Real.fromInt maxRf

      val wrf1 =
        List.foldl (fn (s, acc) =>
          let
            val l1 = Option.getOpt (#branchLength s, 0.0)
            val l2 =
              case StringMap.find (m2, #key s) of
                SOME s2 => Option.getOpt (#branchLength s2, 0.0)
              | NONE => 0.0
          in
            acc + Real.abs (l1 - l2)
          end) 0.0 sp1
      val wrf2 =
        List.foldl (fn (s, acc) =>
          if StringMap.member (m1, #key s) then acc
          else acc + Real.abs (Option.getOpt (#branchLength s, 0.0))) 0.0 sp2
    in
      {
        rf = rf,
        maxRf = maxRf,
        normalizedRf = normRf,
        weightedRf = wrf1 + wrf2
      }
    end
    handle exn => wrapExn exn

  (* ---- Consensus Tree ---- *)

  fun splitsCompatible (a : bool vector, b : bool vector) : bool =
    let
      val n = Vector.length a
      val cTT = ref false
      val cTF = ref false
      val cFT = ref false
      val cFF = ref false
      val i = ref 0
    in
      while !i < n do
        let
          val va = Vector.sub (a, !i)
          val vb = Vector.sub (b, !i)
        in
          if va then
            (if vb then cTT := true else cTF := true)
          else
            (if vb then cFT := true else cFF := true);
          i := !i + 1
        end;
      not (!cTT andalso !cTF andalso !cFT andalso !cFF)
    end

  fun consensus (rule : consensus_rule) (trees : tree list) : tree =
    case trees of
      [] => failBio (BioError.InvalidArgument, "EMPTY_TREE_LIST", "consensus requires at least one tree", NONE)
    | firstTree :: restTrees =>
        let
          val () =
            case rule of
              ThresholdConsensus p =>
                if p <= 0.5 orelse p > 1.0 orelse not (Real.isFinite p) then
                  failBio (BioError.InvalidArgument, "INVALID_THRESHOLD",
                           "ThresholdConsensus requires p in (0.5, 1.0]", NONE)
                else ()
            | _ => ()
          val (taxaVec, taxonIdx) = canonicalTaxa firstTree
          val nTax = Vector.length taxaVec
          val nTrees = List.length trees

          fun checkSameTaxa t =
            let val (tv, _) = canonicalTaxa t
            in
              if Vector.length tv <> nTax then
                failBio (BioError.InvalidArgument, "LEAF_SET_MISMATCH",
                         "consensus requires identical leaf sets", NONE)
              else
                let
                  fun loop i =
                    if i >= nTax then ()
                    else if Vector.sub (tv, i) = Vector.sub (taxaVec, i) then loop (i + 1)
                    else failBio (BioError.InvalidArgument, "LEAF_SET_MISMATCH",
                                  "consensus requires identical leaf sets", NONE)
                in
                  loop 0
                end
            end
          val () = List.app checkSameTaxa restTrees

          (* Accumulate split frequencies and branch lengths *)
          type entry = {
            sideA : bool vector,
            countA : int,
            occ : int,
            lenSum : real,
            lenCount : int
          }
          val accMap : entry StringMap.map ref = ref StringMap.empty
          fun addTreeSplits t =
            let
              val sps = unrootedBipartitions (taxaVec, taxonIdx, t)
            in
              List.app (fn s =>
                case StringMap.find (!accMap, #key s) of
                  NONE =>
                    accMap := StringMap.insert (!accMap, #key s, {
                      sideA = #sideA s,
                      countA = #countA s,
                      occ = 1,
                      lenSum = Option.getOpt (#branchLength s, 0.0),
                      lenCount = if Option.isSome (#branchLength s) then 1 else 0
                    })
                | SOME prev =>
                    accMap := StringMap.insert (!accMap, #key s, {
                      sideA = #sideA prev,
                      countA = #countA prev,
                      occ = #occ prev + 1,
                      lenSum = #lenSum prev + Option.getOpt (#branchLength s, 0.0),
                      lenCount = #lenCount prev + (if Option.isSome (#branchLength s) then 1 else 0)
                    })) sps
            end
          val () = List.app addTreeSplits trees

          val allEntries = StringMap.foldli (fn (k, v, acc) => (k, v) :: acc) [] (!accMap)
          val trivialMap =
            List.foldl (fn ((_, e : entry), m) =>
              if #countA e = nTax - 1 orelse (#countA e = 1) then
                (* Leaf index is the unique false bit when countA = nTax - 1, or 0 when countA = 1 *)
                let
                  val leafBit = if #countA e = 1 then 0 else
                    let
                      fun findF i =
                        if i >= nTax then 0
                        else if not (Vector.sub (#sideA e, i)) then i
                        else findF (i + 1)
                    in findF 0 end
                  val meanLen =
                    if #lenCount e > 0 then SOME (#lenSum e / Real.fromInt (#lenCount e))
                    else NONE
                in
                  IntMap.insert (m, leafBit, meanLen)
                end
              else m) IntMap.empty allEntries

          val nonTrivial =
            List.filter (fn (_, e : entry) => #countA e > 1 andalso #countA e < nTax - 1) allEntries

          (* Orient clade NOT containing taxon 0 so every clade is a proper subset of {1..nTax-1} *)
          fun toOutgroupClade (k, e : entry) =
            let
              val cladeBits = Vector.map not (#sideA e) (* sideA[0] = true, so cladeBits[0] = false *)
              val cladeSize = nTax - (#countA e)
              val sup = 100.0 * Real.fromInt (#occ e) / Real.fromInt nTrees
              val meanLen =
                if #lenCount e > 0 then SOME (#lenSum e / Real.fromInt (#lenCount e))
                else NONE
            in
              {
                key = k,
                sideA = #sideA e,
                cladeBits = cladeBits,
                cladeSize = cladeSize,
                occ = #occ e,
                support = sup,
                branchLength = meanLen
              }
            end

          val selected =
            case rule of
              StrictConsensus =>
                List.map toOutgroupClade (List.filter (fn (_, e : entry) => #occ e = nTrees) nonTrivial)
            | MajorityRule =>
                List.map toOutgroupClade (List.filter (fn (_, e : entry) => 2 * (#occ e) > nTrees) nonTrivial)
            | ThresholdConsensus p =>
                List.map toOutgroupClade (List.filter (fn (_, e : entry) =>
                  Real.fromInt (#occ e) / Real.fromInt nTrees >= p) nonTrivial)
            | ExtendedMajorityRule =>
                let
                  val maj = List.filter (fn (_, e : entry) => 2 * (#occ e) > nTrees) nonTrivial
                  val minor = List.filter (fn (_, e : entry) => 2 * (#occ e) <= nTrees) nonTrivial
                  val sortedMinor =
                    ListSort.sort (fn ((k1, e1 : entry), (k2, e2 : entry)) =>
                      case Int.compare (#occ e2, #occ e1) of
                        EQUAL => String.compare (k1, k2)
                      | ord => ord) minor
                  val accepted = ref (List.map toOutgroupClade maj)
                in
                  List.app (fn item as (_, e : entry) =>
                    if List.all (fn acc => splitsCompatible (#sideA e, #sideA acc)) (!accepted) then
                      accepted := toOutgroupClade item :: (!accepted)
                    else ()) sortedMinor;
                  !accepted
                end

          (* Sort selected clades by descending cladeSize *)
          val sortedClades =
            ListSort.sort (fn (a, b) => Int.compare (#cladeSize b, #cladeSize a)) selected

          (* Mutable tree builder over leaf indices *)
          datatype cnode =
              CLeaf of int * real option
            | CInternal of {
                support : real option,
                branchLength : real option,
                cladeMask : bool vector,
                children : cnode list ref
              }

          fun buildFromCNode (CLeaf (idx, blen)) : node =
                Node {
                  id = 0,
                  name = SOME (Vector.sub (taxaVec, idx)),
                  branchLength = blen,
                  support = NONE,
                  meta = [],
                  children = []
                }
            | buildFromCNode (CInternal {support, branchLength, children, ...}) : node =
                Node {
                  id = 0,
                  name = NONE,
                  branchLength = branchLength,
                  support = support,
                  meta = [],
                  children = List.map buildFromCNode (!children)
                }

          val leafNodes =
            List.tabulate (nTax, fn i =>
              CLeaf (i, case IntMap.find (trivialMap, i) of SOME opt => opt | NONE => NONE))
          val rootCNode = CInternal {
            support = NONE,
            branchLength = NONE,
            cladeMask = Vector.tabulate (nTax, fn _ => true),
            children = ref leafNodes
          }

          fun cnodeSubsetOf (CLeaf (i, _), mask : bool vector) : bool = Vector.sub (mask, i)
            | cnodeSubsetOf (CInternal {cladeMask, ...}, mask : bool vector) : bool =
                let
                  fun check i =
                    if i >= nTax then true
                    else if Vector.sub (cladeMask, i) andalso not (Vector.sub (mask, i)) then false
                    else check (i + 1)
                in check 0 end

          fun insertClade (CInternal {children, ...}, cl) : unit =
                let
                  val mask = #cladeBits cl
                  (* Find if an existing child completely contains mask *)
                  fun findContainer [] = NONE
                    | findContainer ((ch as CInternal {cladeMask = cm, ...}) :: rest) =
                        let
                          fun maskSubOf i =
                            if i >= nTax then true
                            else if Vector.sub (mask, i) andalso not (Vector.sub (cm, i)) then false
                            else maskSubOf (i + 1)
                        in
                          if maskSubOf 0 then SOME ch else findContainer rest
                        end
                    | findContainer (_ :: rest) = findContainer rest
                in
                  case findContainer (!children) of
                    SOME subNd => insertClade (subNd, cl)
                  | NONE =>
                      let
                        val (inside, outside) =
                          List.partition (fn ch => cnodeSubsetOf (ch, mask)) (!children)
                        val newNd = CInternal {
                          support = SOME (#support cl),
                          branchLength = #branchLength cl,
                          cladeMask = mask,
                          children = ref inside
                        }
                      in
                        children := newNd :: outside
                      end
                end
            | insertClade (CLeaf _, _) = ()
        in
          if nTax = 0 then failBio (BioError.InvalidArgument, "EMPTY_TREE", "cannot compute consensus of empty tree", NONE)
          else if nTax = 1 then
            {name = NONE, rooted = false, root = reassignIds (buildFromCNode (hd leafNodes))}
          else
            (List.app (fn cl => insertClade (rootCNode, cl)) sortedClades;
             {name = NONE, rooted = false, root = reassignIds (buildFromCNode rootCNode)})
        end
    handle exn => wrapExn exn
end
