(* Many-sorted first-order signatures with algebraic theory properties,
   mixfix operator syntax declarations, and deterministic SHA-256
   fingerprints (docs/plans/lib/logic.md, M1). *)

(* Implements: SIGNATURE *)
structure Signature :> SIGNATURE =
struct
  exception LogicError of string

  type sort_id = int
  type symbol_id = int

  datatype theory_prop =
      Commutative
    | Associative
    | Identity of symbol_id
    | Idempotent

  datatype assoc =
      AssocLeft
    | AssocRight
    | AssocNone

  datatype mixfix_part =
      Hole
    | Token of string

  type syntax_spec = {
    parts : mixfix_part list,
    precedence : int,
    assoc : assoc,
    unicodeTokens : string list option
  }

  type symbol_info = {
    id : symbol_id,
    name : string,
    argSorts : sort_id list,
    resultSort : sort_id,
    props : theory_prop list,
    syntax : syntax_spec option
  }

  (* ---- Internal Persistent AVL Map ---- *)

  datatype ('k, 'v) avl =
      Empty
    | Node of int * ('k, 'v) avl * 'k * 'v * ('k, 'v) avl

  fun avlHeight Empty = 0
    | avlHeight (Node (h, _, _, _, _)) = h

  fun avlMk (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      Node (1 + (if hl >= hr then hl else hr), l, k, v, r)
    end

  fun avlBalance (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      if hl > hr + 1 then
        (case l of
           Node (_, ll, lk, lv, lr) =>
             if avlHeight ll >= avlHeight lr then
               avlMk (ll, lk, lv, avlMk (lr, k, v, r))
             else
               (case lr of
                  Node (_, lrl, lrk, lrv, lrr) =>
                    avlMk (avlMk (ll, lk, lv, lrl), lrk, lrv, avlMk (lrr, k, v, r))
                | Empty => avlMk (l, k, v, r))
         | Empty => avlMk (l, k, v, r))
      else if hr > hl + 1 then
        (case r of
           Node (_, rl, rk, rv, rr) =>
             if avlHeight rr >= avlHeight rl then
               avlMk (avlMk (l, k, v, rl), rk, rv, rr)
             else
               (case rl of
                  Node (_, rll, rlk, rlv, rlr) =>
                    avlMk (avlMk (l, k, v, rll), rlk, rlv, avlMk (rlr, rk, rv, rr))
                | Empty => avlMk (l, k, v, r))
         | Empty => avlMk (l, k, v, r))
      else
        avlMk (l, k, v, r)
    end

  fun avlLookup (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k) : 'v option =
    case tree of
      Empty => NONE
    | Node (_, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlLookup cmp (l, key)
         | GREATER => avlLookup cmp (r, key)
         | EQUAL => SOME v)

  fun avlInsert (cmp : 'k * 'k -> order) (tree : ('k, 'v) avl, key : 'k, value : 'v) : ('k, 'v) avl =
    case tree of
      Empty => Node (1, Empty, key, value, Empty)
    | Node (h, l, k, v, r) =>
        (case cmp (key, k) of
           LESS => avlBalance (avlInsert cmp (l, key, value), k, v, r)
         | GREATER => avlBalance (l, k, v, avlInsert cmp (r, key, value))
         | EQUAL => Node (h, l, key, value, r))

  fun avlFoldl (f : 'k * 'v * 'a -> 'a) (acc : 'a) (tree : ('k, 'v) avl) : 'a =
    case tree of
      Empty => acc
    | Node (_, l, k, v, r) =>
        let
          val accL = avlFoldl f acc l
          val accM = f (k, v, accL)
        in
          avlFoldl f accM r
        end

  (* ---- Signature State & Limits ---- *)

  type t = {
    sortCount : int,
    sortsById : (sort_id, string) avl,
    sortsByName : (string, sort_id) avl,
    symCount : int,
    symsById : (symbol_id, symbol_info) avl,
    symsByName : (string, symbol_id) avl
  }

  val maxSorts : int = 4096
  val maxSymbols : int = 16384

  val empty : t = {
    sortCount = 0,
    sortsById = Empty,
    sortsByName = Empty,
    symCount = 0,
    symsById = Empty,
    symsByName = Empty
  }

  (* ---- Sorts ---- *)

  fun findSort (s : t, name : string) : sort_id option =
    avlLookup String.compare (#sortsByName s, name)

  fun requireSort (s : t, name : string) : sort_id =
    case findSort (s, name) of
      SOME id => id
    | NONE => raise LogicError ("Signature.requireSort: unknown sort \"" ^ name ^ "\"")

  fun sortName (s : t, id : sort_id) : string =
    case avlLookup Int.compare (#sortsById s, id) of
      SOME name => name
    | NONE => raise LogicError ("Signature.sortName: unknown sort_id " ^ Int.toString id)

  fun hasSort (s : t, id : sort_id) : bool =
    Option.isSome (avlLookup Int.compare (#sortsById s, id))

  fun addSort (s : t, name : string) : t * sort_id =
    if name = "" then
      raise LogicError "Signature.addSort: sort name must be non-empty"
    else if #sortCount s >= maxSorts then
      raise LogicError "Signature.addSort: maximum number of sorts exceeded"
    else
      case findSort (s, name) of
        SOME _ =>
          raise LogicError ("Signature.addSort: duplicate sort \"" ^ name ^ "\"")
      | NONE =>
          let
            val id = #sortCount s
            val s' : t = {
              sortCount = id + 1,
              sortsById = avlInsert Int.compare (#sortsById s, id, name),
              sortsByName = avlInsert String.compare (#sortsByName s, name, id),
              symCount = #symCount s,
              symsById = #symsById s,
              symsByName = #symsByName s
            }
          in
            (s', id)
          end

  fun sorts (s : t) : sort_id list =
    List.tabulate (#sortCount s, fn i => i)

  fun compareSort (a : sort_id, b : sort_id) : order =
    Int.compare (a, b)

  (* ---- Mixfix Syntax Validation & Helpers ---- *)

  fun countTokenParts (parts : mixfix_part list) : int =
    List.foldl
      (fn (Token _, n) => n + 1 | (Hole, n) => n)
      0
      parts

  fun validateUnicodeTokens (expectedTokens : int, utoks : string list) : unit =
    let
      fun check ([], n) =
            if n = expectedTokens then ()
            else
              raise LogicError
                ("Signature: unicode token count mismatch (expected "
                 ^ Int.toString expectedTokens ^ ", got " ^ Int.toString n ^ ")")
        | check (tok :: rest, n) =
            if tok = "" then
              raise LogicError "Signature: unicode token must be non-empty"
            else
              check (rest, n + 1)
    in
      check (utoks, 0)
    end

  fun validateSyntax (expectedArity : int, syn : syntax_spec) : unit =
    let
      val parts = #parts syn
      fun walk ([], _, holes, toks) = (holes, toks)
        | walk (Hole :: rest, prevHole, holes, toks) =
            if prevHole then
              raise LogicError "Signature: mixfix syntax cannot contain consecutive holes"
            else
              walk (rest, true, holes + 1, toks)
        | walk (Token tok :: rest, _, holes, toks) =
            if tok = "" then
              raise LogicError "Signature: mixfix syntax token must be non-empty"
            else
              walk (rest, false, holes, toks + 1)
    in
      case parts of
        [] => raise LogicError "Signature: mixfix syntax parts must be non-empty"
      | _ =>
          let
            val (holes, toks) = walk (parts, false, 0, 0)
          in
            if toks = 0 then
              raise LogicError "Signature: mixfix syntax must contain at least one token"
            else if holes <> expectedArity then
              raise LogicError
                ("Signature: mixfix hole count mismatch (expected "
                 ^ Int.toString expectedArity ^ ", got " ^ Int.toString holes ^ ")")
            else
              case #unicodeTokens syn of
                NONE => ()
              | SOME utoks => validateUnicodeTokens (toks, utoks)
          end
    end

  fun infixSpec (tok : string, prec : int, assoc : assoc) : syntax_spec =
    if tok = "" then
      raise LogicError "Signature.infixSpec: operator token must be non-empty"
    else
      {parts = [Hole, Token tok, Hole],
       precedence = prec,
       assoc = assoc,
       unicodeTokens = NONE}

  fun prefixSpec (tok : string, prec : int) : syntax_spec =
    if tok = "" then
      raise LogicError "Signature.prefixSpec: operator token must be non-empty"
    else
      {parts = [Token tok, Hole],
       precedence = prec,
       assoc = AssocNone,
       unicodeTokens = NONE}

  fun postfixSpec (tok : string, prec : int) : syntax_spec =
    if tok = "" then
      raise LogicError "Signature.postfixSpec: operator token must be non-empty"
    else
      {parts = [Hole, Token tok],
       precedence = prec,
       assoc = AssocNone,
       unicodeTokens = NONE}

  fun outfixSpec (openTok : string, closeTok : string) : syntax_spec =
    if openTok = "" orelse closeTok = "" then
      raise LogicError "Signature.outfixSpec: outfix tokens must be non-empty"
    else
      {parts = [Token openTok, Hole, Token closeTok],
       precedence = 1000,
       assoc = AssocNone,
       unicodeTokens = NONE}

  fun withUnicode (spec : syntax_spec, toks : string list) : syntax_spec =
    let
      val tokCount = countTokenParts (#parts spec)
      val () = validateUnicodeTokens (tokCount, toks)
    in
      {parts = #parts spec,
       precedence = #precedence spec,
       assoc = #assoc spec,
       unicodeTokens = SOME toks}
    end

  (* ---- Theory Property Validation ---- *)

  fun sameProp (Commutative, Commutative) = true
    | sameProp (Associative, Associative) = true
    | sameProp (Idempotent, Idempotent) = true
    | sameProp (Identity a, Identity b) = a = b
    | sameProp _ = false

  fun validateProps
        (s : t, argSorts : sort_id list, resultSort : sort_id, props : theory_prop list)
        : theory_prop list =
    let
      val isHomogBin =
        case argSorts of
          [s1, s2] => s1 = resultSort andalso s2 = resultSort
        | _ => false

      fun checkProp (p : theory_prop, seenId : symbol_id option, revAcc : theory_prop list)
            : symbol_id option * theory_prop list =
        let
          val () =
            if isHomogBin then ()
            else
              raise LogicError
                "Signature.addSymbol: algebraic theory property requires homogeneous binary rank"
          val seenId' =
            case p of
              Commutative => seenId
            | Associative => seenId
            | Idempotent => seenId
            | Identity e =>
                (case avlLookup Int.compare (#symsById s, e) of
                   NONE =>
                     raise LogicError
                       ("Signature.addSymbol: unknown identity symbol_id " ^ Int.toString e)
                 | SOME einfo =>
                     if not (List.null (#argSorts einfo)) orelse #resultSort einfo <> resultSort then
                       raise LogicError
                         ("Signature.addSymbol: identity symbol \"" ^ #name einfo
                          ^ "\" must be a nullary constant of matching sort")
                     else
                       (case seenId of
                          NONE => SOME e
                        | SOME prev =>
                            if prev = e then seenId
                            else
                              raise LogicError
                                "Signature.addSymbol: conflicting identity constants declared"))
          val revAcc' =
            if List.exists (fn q => sameProp (p, q)) revAcc then revAcc
            else p :: revAcc
        in
          (seenId', revAcc')
        end

      fun go ([], _, revAcc) = List.rev revAcc
        | go (p :: rest, seenId, revAcc) =
            let
              val (seenId', revAcc') = checkProp (p, seenId, revAcc)
            in
              go (rest, seenId', revAcc')
            end
    in
      go (props, NONE, [])
    end

  (* ---- Symbols ---- *)

  fun findSymbol (s : t, name : string) : symbol_id option =
    avlLookup String.compare (#symsByName s, name)

  fun requireSymbol (s : t, name : string) : symbol_id =
    case findSymbol (s, name) of
      SOME id => id
    | NONE => raise LogicError ("Signature.requireSymbol: unknown symbol \"" ^ name ^ "\"")

  fun symbolInfo (s : t, id : symbol_id) : symbol_info =
    case avlLookup Int.compare (#symsById s, id) of
      SOME info => info
    | NONE => raise LogicError ("Signature.symbolInfo: unknown symbol_id " ^ Int.toString id)

  fun addSymbol
        (s : t,
         {name, argSorts, resultSort, props, syntax} : {
           name : string,
           argSorts : sort_id list,
           resultSort : sort_id,
           props : theory_prop list,
           syntax : syntax_spec option
         }) : t * symbol_id =
    if name = "" then
      raise LogicError "Signature.addSymbol: symbol name must be non-empty"
    else if #symCount s >= maxSymbols then
      raise LogicError "Signature.addSymbol: maximum number of symbols exceeded"
    else
      case findSymbol (s, name) of
        SOME _ =>
          raise LogicError ("Signature.addSymbol: duplicate symbol \"" ^ name ^ "\"")
      | NONE =>
          let
            val () =
              if hasSort (s, resultSort) then ()
              else
                raise LogicError
                  ("Signature.addSymbol: unknown result sort_id " ^ Int.toString resultSort)
            val () =
              List.app
                (fn sid =>
                   if hasSort (s, sid) then ()
                   else
                     raise LogicError
                       ("Signature.addSymbol: unknown argument sort_id " ^ Int.toString sid))
                argSorts
            val cleanProps = validateProps (s, argSorts, resultSort, props)
            val () =
              case syntax of
                NONE => ()
              | SOME syn => validateSyntax (List.length argSorts, syn)
            val id = #symCount s
            val info : symbol_info = {
              id = id,
              name = name,
              argSorts = argSorts,
              resultSort = resultSort,
              props = cleanProps,
              syntax = syntax
            }
            val s' : t = {
              sortCount = #sortCount s,
              sortsById = #sortsById s,
              sortsByName = #sortsByName s,
              symCount = id + 1,
              symsById = avlInsert Int.compare (#symsById s, id, info),
              symsByName = avlInsert String.compare (#symsByName s, name, id)
            }
          in
            (s', id)
          end

  fun setSyntax (s : t, id : symbol_id, syn : syntax_spec) : t =
    let
      val info = symbolInfo (s, id)
      val () = validateSyntax (List.length (#argSorts info), syn)
      val info' : symbol_info = {
        id = #id info,
        name = #name info,
        argSorts = #argSorts info,
        resultSort = #resultSort info,
        props = #props info,
        syntax = SOME syn
      }
    in
      {
        sortCount = #sortCount s,
        sortsById = #sortsById s,
        sortsByName = #sortsByName s,
        symCount = #symCount s,
        symsById = avlInsert Int.compare (#symsById s, id, info'),
        symsByName = #symsByName s
      }
    end

  fun symbols (s : t) : symbol_id list =
    List.tabulate (#symCount s, fn i => i)

  fun arity (s : t, id : symbol_id) : int =
    List.length (#argSorts (symbolInfo (s, id)))

  fun hasPropC (props : theory_prop list) : bool =
    List.exists (fn Commutative => true | _ => false) props

  fun hasPropA (props : theory_prop list) : bool =
    List.exists (fn Associative => true | _ => false) props

  fun hasPropIdem (props : theory_prop list) : bool =
    List.exists (fn Idempotent => true | _ => false) props

  fun findPropIdentity (props : theory_prop list) : symbol_id option =
    case props of
      [] => NONE
    | Identity e :: _ => SOME e
    | _ :: rest => findPropIdentity rest

  fun isCommutative (s : t, id : symbol_id) : bool =
    hasPropC (#props (symbolInfo (s, id)))

  fun isAssociative (s : t, id : symbol_id) : bool =
    hasPropA (#props (symbolInfo (s, id)))

  fun isAc (s : t, id : symbol_id) : bool =
    let
      val props = #props (symbolInfo (s, id))
    in
      hasPropA props andalso hasPropC props
    end

  fun identityOf (s : t, id : symbol_id) : symbol_id option =
    findPropIdentity (#props (symbolInfo (s, id)))

  fun isIdempotent (s : t, id : symbol_id) : bool =
    hasPropIdem (#props (symbolInfo (s, id)))

  fun compareSymbol (a : symbol_id, b : symbol_id) : order =
    Int.compare (a, b)

  (* ---- Deterministic SHA-256 Fingerprint ---- *)

  fun encRaw (ctx : Sha256.context, s : string) : Sha256.context =
    Sha256.update (ctx, s)

  fun encInt (ctx : Sha256.context, n : int) : Sha256.context =
    encRaw (ctx, Int.toString n ^ ";")

  fun encStr (ctx : Sha256.context, s : string) : Sha256.context =
    encRaw (encRaw (encRaw (ctx, Int.toString (String.size s) ^ ":"), s), ";")

  fun encAssoc (ctx : Sha256.context, a : assoc) : Sha256.context =
    case a of
      AssocLeft => encRaw (ctx, "L;")
    | AssocRight => encRaw (ctx, "R;")
    | AssocNone => encRaw (ctx, "N;")

  fun encPart (part : mixfix_part, ctx : Sha256.context) : Sha256.context =
    case part of
      Hole => encRaw (ctx, "H;")
    | Token tok => encStr (encRaw (ctx, "T:"), tok)

  fun encSyntax (ctx : Sha256.context, synOpt : syntax_spec option) : Sha256.context =
    case synOpt of
      NONE => encRaw (ctx, "SYN=N;")
    | SOME syn =>
        let
          val ctx1 = encRaw (ctx, "SYN=S;")
          val ctx2 = encInt (ctx1, #precedence syn)
          val ctx3 = encAssoc (ctx2, #assoc syn)
          val ctx4 = encInt (ctx3, List.length (#parts syn))
          val ctx5 = List.foldl encPart ctx4 (#parts syn)
        in
          case #unicodeTokens syn of
            NONE => encRaw (ctx5, "U=N;")
          | SOME utoks =>
              let
                val ctx6 = encInt (encRaw (ctx5, "U=S;"), List.length utoks)
              in
                List.foldl (fn (u, c) => encStr (c, u)) ctx6 utoks
              end
        end

  fun encSymbol (_ : symbol_id, info : symbol_info, ctx : Sha256.context) : Sha256.context =
    let
      val ctx1 = encInt (ctx, #id info)
      val ctx2 = encStr (ctx1, #name info)
      val ctx3 = encInt (ctx2, List.length (#argSorts info))
      val ctx4 = List.foldl (fn (sid, c) => encInt (c, sid)) ctx3 (#argSorts info)
      val ctx5 = encInt (ctx4, #resultSort info)
      val props = #props info
      val propBits =
        "C=" ^ (if hasPropC props then "1" else "0")
        ^ ";A=" ^ (if hasPropA props then "1" else "0")
        ^ ";I=" ^ (if hasPropIdem props then "1" else "0")
        ^ ";E="
        ^ (case findPropIdentity props of
             NONE => "N;"
           | SOME e => "S:" ^ Int.toString e ^ ";")
      val ctx6 = encRaw (ctx5, propBits)
    in
      encSyntax (ctx6, #syntax info)
    end

  fun fingerprint (s : t) : string =
    let
      val ctx0 = encRaw (Sha256.empty, "RUNE-LOGIC-SIG-V1;")
      val ctx1 = encInt (ctx0, #sortCount s)
      val ctx2 =
        avlFoldl
          (fn (sid, name, c) => encStr (encInt (c, sid), name))
          ctx1
          (#sortsById s)
      val ctx3 = encInt (ctx2, #symCount s)
      val ctx4 = avlFoldl encSymbol ctx3 (#symsById s)
    in
      Hex.fromBytes (Sha256.finish ctx4)
    end
end
