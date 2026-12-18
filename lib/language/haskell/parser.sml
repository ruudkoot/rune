(* Implements: HS_PARSER *)
structure HsParser :> HS_PARSER =
struct
  structure T = HsToken
  structure A = HsAst
  structure L = HsLayout

  datatype annotations = Bare | Spans | Full
  type options = {lexer : HsLexer.options, annotations : annotations}
  val defaults : options = {lexer = HsLexer.defaults, annotations = Full}

  (* ---- the state of a parse ---- *)

  val mode = ref Full
  val file = ref ""
  (* tokens passed so far, which numbers them *)
  val seq = ref 0
  (* tokens passed that no node owns yet, the last first *)
  val pending : (int * A.tok) list ref = ref []
  val tracing = ref false
  val trace : T.token list ref = ref []

  val cur = L.current

  fun fail msg = L.fail msg

  (* where each token passed begins, by its number *)
  val starts : int array ref = ref (Array.array (0, 0))

  fun noteStart () =
    let val k = !seq val a = !starts
    in
      if k >= Array.length a then
        let val b = Array.array (2 * k + 64, 0)
        in Array.copy {src = a, dst = b, di = 0}; starts := b end
      else ();
      Array.update (!starts, k, L.currentStart ())
    end

  (* the token `t` passed, owned by the node to be, which `tok` makes *)
  fun note (t, tok : unit -> A.tok) =
    ((case !mode of
        Full => (pending := (!seq, tok ()) :: !pending; noteStart ())
      | Spans => noteStart ()
      | Bare => ());
     if !tracing then trace := t :: !trace else ();
     seq := !seq + 1)

  fun passed () =
    let val {start, stop, ...} = L.here ()
    in {trivia = L.trivia (), start = start, stop = stop} end

  fun advance () =
    ((case !mode of
        Full => (pending := (!seq, passed ()) :: !pending; noteStart ())
      | Spans => noteStart ()
      | Bare => ());
     if !tracing then trace := !cur :: !trace else ();
     seq := !seq + 1;
     L.advance ())

  (* the close of a layout block that parse-error(t) took *)
  fun noteClose () =
    note (T.VRBRACE, fn () => let val a = L.currentStart () in {trivia = [], start = a, stop = a} end)

  (* Where a node begins: the number of the next token. *)
  type mark = int

  fun mark () : mark = !seq

  (* where the token numbered `k` begins, or the current one if it is not
     passed yet *)
  fun startOf k = if k < !seq then Array.sub (!starts, k) else L.currentStart ()

  (* the tokens passed since the mark that no node below took, in order *)
  fun take s =
    let
      fun go ((e as (k, t)) :: r, acc) = if k >= s then go (r, t :: acc) else (pending := e :: r; acc)
        | go ([], acc) = (pending := []; acc)
    in
      go (!pending, [])
    end

  fun ann (s : mark) : A.ann =
    case !mode of
      Bare => A.noAnn
    | Spans => let val a = startOf s in {span = {file = !file, start = a, stop = Int.max (a, L.lastStop ())}, toks = []} end
    | Full => let val a = startOf s in {span = {file = !file, start = a, stop = Int.max (a, L.lastStop ())}, toks = take s} end

  (* the annotation of a node that ends at `stop`, before the last token passed *)
  fun annUpTo (s : mark, stop) : A.ann =
    case !mode of
      Bare => A.noAnn
    | Spans => {span = {file = !file, start = startOf s, stop = stop}, toks = []}
    | Full => {span = {file = !file, start = startOf s, stop = stop}, toks = take s}

  (* an annotation that holds the tokens of others besides its own *)
  fun mergeToks (a : A.tok list, b : A.tok list) =
    case (a, b) of
      ([], _) => b
    | (_, []) => a
    | (x :: r, y :: s) => if #start x <= #start y then x :: mergeToks (r, b) else y :: mergeToks (a, s)
  fun absorb ({span, toks} : A.ann, more : A.tok list) : A.ann = {span = span, toks = mergeToks (toks, more)}
  fun toksOf ({toks, ...} : A.ann) = toks
  fun spanOf ({span, ...} : A.ann) = span
  fun joinAnn (a : A.ann, b : A.ann) : A.ann =
    case !mode of
      Bare => A.noAnn
    | _ => {span = HsSource.join (spanOf a, spanOf b), toks = []}

  fun failAt (a : A.ann, msg) =
    case !mode of
      Bare => fail msg
    | _ => raise HsSource.Error (spanOf a, msg)

  (* an error over what was read since the mark `s` *)
  fun failFrom (s : mark, msg) =
    case !mode of
      Bare => fail msg
    | _ => let val a = startOf s in raise HsSource.Error ({file = !file, start = a, stop = Int.max (a, L.lastStop ())}, msg) end

  fun mkE s x = A.E (ann s, x)
  fun mkP s x = A.P (ann s, x)
  fun mkT s x = A.T (ann s, x)
  fun mkD s x = A.D (ann s, x)
  fun mkS s x = A.S (ann s, x)
  fun mkName s q = A.Name (ann s, q)
  fun mkC s x = A.C (ann s, x)
  fun mkEnt s x = A.Ent (ann s, x)

  fun q0 n : A.qname = {qual = "", name = n}

  (* the language of the module being read (HsLanguage), which `run` sets
     for each file: what a feature allows is the module's own *)
  val language = ref (HsLanguage.ofEdition HsLanguage.Haskell98)
  fun on f = HsLanguage.has (!language, f)
  (* the module's LexicalNegation, under which a `VARSYM "-"` is an
     operator and never a negation, and its NumDecimals, which `literal`
     reads: set with `language` *)
  val lexicalNeg = ref false
  val numDecimals = ref false

  (* a construct an extension would read, which a module lacking it leaves
     unread where it starts, so that the module's body ends there: the
     token's offset, and what would allow it (D11) *)
  val leftOver : (int * HsLanguage.wants) option ref = ref NONE
  fun leave wants = leftOver := SOME (L.currentStart (), wants)

  fun expectedText (what, ctx) = "expected " ^ what ^ (if ctx = "" then "" else " " ^ ctx) ^ ", found " ^ T.describe (!cur)

  fun expected (what, ctx) = fail (expectedText (what, ctx))

  fun expect (t, ctx) = if !cur = t then advance () else expected ("`" ^ T.show t ^ "`", ctx)

  (* A refusal of a construct that `wants` would allow (the haskell2010
     roadmap's D11): its message, its first line as it was, and the hint
     after it, which names what would allow it and how to turn that on *)
  fun hinted (msg, wants) = msg ^ "\n" ^ HsLanguage.hint (!language, wants)

  (* `expect`, with the hint `wantsOf` gives of the token found instead,
     where it gives one *)
  fun expectOr (t, ctx, wantsOf) =
    if !cur = t then advance ()
    else
      case wantsOf (!cur) of
        SOME wants => fail (hinted (expectedText ("`" ^ T.show t ^ "`", ctx), wants))
      | NONE => expected ("`" ^ T.show t ^ "`", ctx)

  (* `expected`, with the hint `wantsOf` gives of the token found *)
  fun expectedOr (what, ctx, wantsOf) =
    case wantsOf (!cur) of
      SOME wants => fail (hinted (expectedText (what, ctx), wants))
    | NONE => expected (what, ctx)

  (* whether the token found is a semicolon, an explicit one or layout's,
     before `t` *)
  fun semiBefore t tok = (tok = T.SEMI orelse tok = T.VSEMI) andalso L.peek 0 = t

  (* whether the module's language lacks the feature `f` *)
  fun lacking f = not (on f)

  (* a type variable of a declaration's head with its kind, `(a :: k)`,
     found where a module lacking KindSignatures refuses it (D11) *)
  fun kindSigned tok =
    if tok = T.LPAREN andalso lacking HsLanguage.KindSignatures
       andalso (case (L.peek 0, L.peek 1) of (T.VARID _, T.DCOLON) => true | _ => false)
    then SOME (HsLanguage.One "KindSignatures")
    else NONE

  (* a field without `= e`, at the `,` or `}` after it: a pun, which
     NamedFieldPuns allows *)
  fun punned t = if t = T.COMMA orelse t = T.RBRACE then SOME (HsLanguage.One "NamedFieldPuns") else NONE

  (* a bang where an expression is read: GHC's proposal 229 makes `a !b`
     a bang pattern under BangPatterns, as GHC refuses it in an expression *)
  val bangInExp =
    "`!` with a space or an opening token before it and none after it, a bang pattern under BangPatterns, " ^
    "in an expression: a space after it makes it the operator"

  (* a `!` where a pattern is wanted, in a module lacking BangPatterns: a
     bang pattern, which BangPatterns allows *)
  fun bangWanted t =
    case t of
      T.VARSYM "!" => if lacking HsLanguage.BangPatterns then SOME (HsLanguage.One "BangPatterns") else NONE
    | _ => NONE

  (* a `::` after a pattern in parentheses: a pattern's signature, which
     ScopedTypeVariables allows *)
  fun patSigned t =
    if t = T.DCOLON andalso lacking HsLanguage.ScopedTypeVariables then SOME (HsLanguage.One "ScopedTypeVariables") else NONE

  (* what would allow the construct left unread at the token found, where
     the module's body ends at it *)
  fun leftUnread (_ : T.token) =
    case !leftOver of
      SOME (at, wants) => if at = L.currentStart () then SOME wants else NONE
    | NONE => NONE

  (* ---- names ---- *)

  fun varid ctx =
    case !cur of
      T.VARID s => let val m = mark () in advance (); mkName m (q0 s) end
    | _ => expected ("a variable", ctx)

  fun conid ctx =
    case !cur of
      T.CONID s => let val m = mark () in advance (); mkName m (q0 s) end
    | T.LBRACKET =>
        (case L.peek 0 of
           T.RBRACKET => fail ("`[]` " ^ ctx ^ ": the list's constructor is built-in syntax, which no declaration defines")
         | _ => expected ("a constructor", ctx))
    | T.LPAREN =>
        (case L.peek 0 of
           T.RPAREN => fail ("`()` " ^ ctx ^ ": the unit's constructor is built-in syntax, which no declaration defines")
         | T.COMMA => fail ("a tuple's constructor " ^ ctx ^ ": it is built-in syntax, which no declaration defines")
         | _ => expected ("a constructor", ctx))
    | _ => expected ("a constructor", ctx)

  val dotted = ref false

  (* the record syntax at the current token refused (NoTraditionalRecordSyntax) *)
  fun noRecords what =
    fail (hinted (what ^ ", with TraditionalRecordSyntax turned off", HsLanguage.One "TraditionalRecordSyntax"))

  fun modid ctx =
    case !cur of
      T.CONID s => let val m = mark () in advance (); mkName m (q0 s) end
    | T.QCONID (q, s) =>
        if !dotted then let val m = mark () in advance (); mkName m (q0 (q ^ "." ^ s)) end
        else fail (hinted ("a dotted module name" ^ (if ctx = "" then "" else " " ^ ctx) ^ ", `" ^ q ^ "." ^ s ^
                           "`, which Haskell 98 does not have", HsLanguage.One "HierarchicalModules"))
    | _ => expected ("a module name", ctx)

  (* var: varid or ( varsym ) *)
  fun var ctx =
    case !cur of
      T.VARID s => let val m = mark () in advance (); mkName m (q0 s) end
    | T.LPAREN =>
        let val m = mark ()
        in
          advance ();
          case !cur of
            T.VARSYM s => (advance (); expect (T.RPAREN, "after an operator in parentheses"); mkName m (q0 s))
          | _ => expected ("an operator in parentheses", ctx)
        end
    | _ => expected ("a variable", ctx)

  fun qvar ctx =
    case !cur of
      T.VARID s => let val m = mark () in advance (); mkName m (q0 s) end
    | T.QVARID (q, s) => let val m = mark () in advance (); mkName m {qual = q, name = s} end
    | T.LPAREN =>
        let val m = mark ()
        in
          advance ();
          case !cur of
            T.VARSYM s => (advance (); expect (T.RPAREN, "after an operator in parentheses"); mkName m (q0 s))
          | T.QVARSYM (q, s) =>
              (advance (); expect (T.RPAREN, "after an operator in parentheses"); mkName m {qual = q, name = s})
          | _ => expected ("an operator in parentheses", ctx)
        end
    | _ => expected ("a variable", ctx)

  fun con ctx =
    case !cur of
      T.CONID s => let val m = mark () in advance (); mkName m (q0 s) end
    | T.LPAREN =>
        let val m = mark ()
        in
          advance ();
          case !cur of
            T.CONSYM s =>
              (advance (); expect (T.RPAREN, "after a constructor operator in parentheses"); mkName m (q0 s))
          | _ => expected ("a constructor operator in parentheses", ctx)
        end
    | T.LBRACKET =>
        (case L.peek 0 of
           T.RBRACKET => fail ("`[]` " ^ ctx ^ ": the list's constructor is built-in syntax, which no declaration defines")
         | _ => expected ("a constructor", ctx))
    | _ => expected ("a constructor", ctx)

  fun isOpTok t =
    case t of
      T.VARSYM _ => true | T.QVARSYM _ => true | T.CONSYM _ => true | T.QCONSYM _ => true
    | T.COLON => true | T.BACKQUOTE => true
    | _ => false

  (* a qop, passed if there is one *)
  fun takeQop () : A.qop option =
    let val m = mark ()
    in
      case !cur of
        T.VARSYM s => (advance (); SOME (A.VarOp (mkName m (q0 s))))
      | T.QVARSYM (q, s) => (advance (); SOME (A.VarOp (mkName m {qual = q, name = s})))
      | T.CONSYM s => (advance (); SOME (A.ConOp (mkName m (q0 s))))
      | T.QCONSYM (q, s) => (advance (); SOME (A.ConOp (mkName m {qual = q, name = s})))
      | T.COLON => (advance (); SOME (A.ConOp (mkName m (q0 ":"))))
      | T.BACKQUOTE =>
          let
            val () = advance ()
            val r =
              case !cur of
                T.VARID s => (fn n => A.VarOp n, q0 s)
              | T.QVARID (q, s) => (fn n => A.VarOp n, {qual = q, name = s})
              | T.CONID s => (fn n => A.ConOp n, q0 s)
              | T.QCONID (q, s) => (fn n => A.ConOp n, {qual = q, name = s})
              | _ => expected ("a name", "in backquotes")
          in
            advance ();
            expect (T.BACKQUOTE, "to close a name in backquotes");
            SOME (#1 r (mkName m (#2 r)))
          end
      | _ => NONE
    end

  (* After the `(` of `(,,)`, at its first comma: the name of the tuple
     constructor. *)
  fun commaTuple () : string =
    let
      fun go k =
        case !cur of
          T.COMMA => (advance (); go (k + 1))
        | T.RPAREN => (advance (); k)
        | _ => expected ("`,` or `)`", "in a tuple constructor")
      val k = go 0
    in
      "(" ^ implode (List.tabulate (k, fn _ => #",")) ^ ")"
    end

  (* ---- types ---- *)

  fun startsAtype t =
    case t of
      T.VARID _ => true | T.CONID _ => true | T.QCONID _ => true
    | T.LPAREN => true | T.LBRACKET => true
    | _ => false

  (* A type of a guard of an alternative stops before an arrow outside
     brackets, which the alternative's is (3.13's note) *)
  val stopArrow = ref false

  fun inside f =
    let val old = !stopArrow
    in
      stopArrow := false;
      (f () before stopArrow := old) handle e => (stopArrow := old; raise e)
    end

  (* a type operator's token (TypeOperators): a symbol, a constructor's or
     a variable's, qualified or not, or a name in backquotes, a type
     variable's or a constructor's *)
  fun isTyOp t =
    case t of
      T.VARSYM _ => true | T.CONSYM _ => true | T.QVARSYM _ => true | T.QCONSYM _ => true
    | T.BACKQUOTE => (case L.peek 0 of T.VARID _ => true | T.CONID _ => true | T.QCONID _ => true | _ => false)
    | _ => false

  (* a symbol of a type operator in parentheses, `(+)`, at its `(` *)
  fun isTyOpParen () =
    !cur = T.LPAREN andalso
    (case (L.peek 0, L.peek 1) of
       (T.VARSYM _, T.RPAREN) => true | (T.CONSYM _, T.RPAREN) => true
     | (T.QVARSYM _, T.RPAREN) => true | (T.QCONSYM _, T.RPAREN) => true
     | _ => false)

  (* Is the symbol the kind of types, `*` under StarIsType, and
     UnicodeSyntax's star, U+2605, which is `*` there? *)
  fun isStar s = on HsLanguage.StarIsType andalso (s = "*" orelse (s = "\226\152\133" andalso on HsLanguage.UnicodeSyntax))

  (* the kind of types as a type operator, `*` or UnicodeSyntax's star *)
  fun starType s =
    fail ("`" ^ s ^ "` in a type, with StarIsType on, which makes it the kind of types: as an operator of types it " ^
          "needs NoStarIsType")

  (* a type operator (TypeOperators): a symbol is a constructor, never a
     variable, as a name in backquotes may be *)
  fun tyop () : A.qop =
    let val m = mark ()
    in
      case !cur of
        T.VARSYM s => if isStar s then starType s
                       else (advance (); A.ConOp (mkName m (q0 s)))
      | T.CONSYM s => (advance (); A.ConOp (mkName m (q0 s)))
      | T.QVARSYM (q, s) => (advance (); A.ConOp (mkName m {qual = q, name = s}))
      | T.QCONSYM (q, s) => (advance (); A.ConOp (mkName m {qual = q, name = s}))
      | T.BACKQUOTE =>
          let
            val () = advance ()
            val r =
              case !cur of
                T.VARID v => (fn n => A.VarOp n, q0 v)
              | T.CONID c => (fn n => A.ConOp n, q0 c)
              | T.QCONID (q, c) => (fn n => A.ConOp n, {qual = q, name = c})
              | _ => expected ("a type constructor or a type variable", "in backquotes")
          in
            advance ();
            expect (T.BACKQUOTE, "to close a name in backquotes");
            #1 r (mkName m (#2 r))
          end
      | _ => expected ("an operator", "in a type")
    end

  (* An operator after a type in a module lacking TypeOperators, which 2010
     refuses at once with D11's hint; 98 leaves it, its module's body
     ending there, the hint said where the refusal is. Not `.`, which ends
     `forall a`, ExplicitForAll's (M24's), or follows a module's name,
     `Prelude.()`, a qualified name the Report has not (5.5.1): no operator
     TypeOperators would read there. *)
  fun opLacking (_ : A.ty) =
    let
      val tyOps = HsLanguage.One "TypeOperators"
    in
      if !cur = T.VARSYM "." then ()
      else if HsLanguage.edition (!language) = HsLanguage.Haskell2010 then
        fail (hinted ("an operator in a type, " ^ (case !cur of T.BACKQUOTE => "a name in backquotes" | t => T.describe t) ^
                      ", which TypeOperators allows", tyOps))
      else leave tyOps
    end

  (* a kind (KindSignatures, StandaloneKindSignatures): `*` under
     StarIsType, a name, which the renamer allows where it is Data.Kind's
     `Type` alone, `k1 -> k2`, to the right, and a kind in parentheses; no
     kind variable (PolyKinds) *)
  fun kind () : A.kind =
    let
      val s = mark ()
      val k = katom ()
    in
      case !cur of
        T.RARROW => (advance (); let val r = kind () in A.K (ann s, A.KFun (k, r)) end)
      | _ => k
    end

  and katom () : A.kind =
    let
      val s = mark ()
      (* `Type` named where the library has it, 2010's *)
      fun noKind () =
        if HsLanguage.edition (!language) = HsLanguage.Haskell2010 then expected ("a kind, `*`, `Type` or `k1 -> k2`", "")
        else expected ("a kind, `*` or `k1 -> k2`", "")
    in
      case !cur of
        T.VARSYM "*" =>
          if on HsLanguage.StarIsType then (advance (); A.K (ann s, A.KStar))
          else if HsLanguage.edition (!language) = HsLanguage.Haskell2010 then
            fail ("`*` in a kind, with StarIsType off: `*` is then an operator, and the kind of types is " ^
                  "Data.Kind's `Type`, which Haskell 2010's library has")
          else fail ("`*` in a kind, with StarIsType off: `*` is then an operator, and the kind of types has no "
                     ^ "other name here (no module has Data.Kind's `Type`)")
      | T.CONID c => (advance (); let val n = mkName s (q0 c) in A.K (ann s, A.KCon n) end)
      | T.QCONID (q, c) => (advance (); let val n = mkName s {qual = q, name = c} in A.K (ann s, A.KCon n) end)
      (* UnicodeSyntax's star, U+2605, which is `*` where StarIsType is on *)
      | T.VARSYM "\226\152\133" =>
          if not (on HsLanguage.UnicodeSyntax) then noKind ()
          else if on HsLanguage.StarIsType then (advance (); A.K (ann s, A.KStar))
          else fail ("`\226\152\133` in a kind, with StarIsType off: it is then an operator, as `*` is")
      | T.LPAREN =>
          (advance ();
           let val k = kind ()
           in expect (T.RPAREN, "after a kind in parentheses"); A.K (ann s, A.KParen k) end)
      | _ => noKind ()
    end

  (* `forall tyvar ... .`, at its `forall`: its variables, each once *)
  fun forallBinders () : A.name list =
    let
      val () = advance ()
      fun binders acc =
        case !cur of
          T.VARID "forall" => fail "`forall` as a variable of `forall`, where it is a keyword (ExplicitForAll)"
        | T.VARID v =>
            if List.exists (fn A.Name (_, {name, ...}) => name = v) acc then
              fail ("the type variable `" ^ v ^ "` twice in one `forall`")
            else let val m = mark () in advance (); binders (mkName m (q0 v) :: acc) end
        | T.VARSYM "." => (advance (); List.rev acc)
        | T.LPAREN => fail "a variable of `forall` with a kind, which rhc does not read (KindSignatures)"
        | _ => expected ("a type variable or `.`", "after `forall`")
    in
      binders []
    end

  (* checkContext, below, for a context inside a type *)
  val checkNested : (A.ty -> unit) ref = ref (fn _ => ())

  (* a type; under RankNTypes one that begins with `forall` a polytype *)
  fun ty () : A.ty =
    case !cur of
      T.VARID "forall" => if on HsLanguage.RankNTypes then polyty () else monoty ()
    | _ => monoty ()

  and monoty () : A.ty =
    let
      val s = mark ()
      val b = optype ()
    in
      case !cur of
        T.RARROW =>
          if !stopArrow then b
          else (advance (); let val r = polyty () in mkT s (A.TFun (b, r)) end)
      | _ => b
    end

  (* a type where RankNTypes lets a polytype stand (the haskell2010
     roadmap's M26): after `->`, in parentheses, as a record's field and as
     a synonym's right side, `forall a. t` and `context => t`, the second
     `TForall ([], SOME context, t)`; without the name a type as before.
     The name is asked only at a `forall` or a `=>`, so that a type
     without either costs Haskell 98's parse nothing more *)
  and polyty () : A.ty =
    let val s = mark ()
    in
      case !cur of
        T.VARID "forall" =>
          if on HsLanguage.RankNTypes then
            let val bs = forallBinders ()
                val (c, t) = nestedCtype ()
            in mkT s (A.TForall (bs, c, t)) end
          else monoty ()
      | _ =>
          let val t = monoty ()
          in
            case !cur of
              T.DARROW =>
                if on HsLanguage.RankNTypes then (!checkNested t; advance (); mkT s (A.TForall ([], SOME t, polyty ())))
                else t
            | _ => t
          end
    end

  and nestedCtype () =
    let val t = ty ()
    in
      case !cur of
        T.DARROW => (!checkNested t; advance (); (SOME t, polyty ()))
      | _ => (NONE, t)
    end

  (* btype and operators between btypes, under TypeOperators, a sequence
     HsFixity resolves; they bind more tightly than `->` *)
  and optype () =
    let
      val s = mark ()
      val b = btype ()
    in
      if not (isTyOp (!cur)) then b
      else if on HsLanguage.TypeOperators then
        let
          fun more acc =
            if isTyOp (!cur) then let val q = tyop () val t = btype () in more (A.TA t :: A.TO q :: acc) end
            else List.rev acc
        in
          mkT s (A.TSeq (more [A.TA b]))
        end
      else (opLacking b; b)
    end

  and btype () =
    let
      val s = mark ()
      fun loop acc =
        if startsAtype (!cur) then let val a = atype () in loop (mkT s (A.TApp (acc, a))) end
        else acc
    in
      loop (atype ())
    end

  and atype () =
    let val s = mark ()
    in
      case !cur of
        T.VARID "forall" =>
          if on HsLanguage.RankNTypes then
            fail "`forall` as an argument of a type, which takes it in parentheses (RankNTypes)"
          else if on HsLanguage.ExplicitForAll then
            fail (hinted ("`forall` inside a type, where only a signature's type may begin with it: a type of higher rank",
                          HsLanguage.One "RankNTypes"))
          else (advance (); mkT s (A.TVar (mkName s (q0 "forall"))))
      | T.VARID v => (advance (); mkT s (A.TVar (mkName s (q0 v))))
      | T.CONID c => (advance (); mkT s (A.TCon (mkName s (q0 c))))
      | T.QCONID (q, c) => (advance (); mkT s (A.TCon (mkName s {qual = q, name = c})))
      | T.LBRACKET =>
          (advance ();
           case !cur of
             T.RBRACKET => (advance (); mkT s (A.TCon (mkName s (q0 "[]"))))
           | _ => let val t = inside ty in expect (T.RBRACKET, "to close a list type"); mkT s (A.TList t) end)
      (* a type operator in parentheses, a constructor (TypeOperators);
         without it refused, with D11's hint *)
      | T.LPAREN =>
          if isTyOpParen () andalso lacking HsLanguage.TypeOperators then
            (advance (); expectedOr ("a type", "", fn _ => SOME (HsLanguage.One "TypeOperators")))
          else if isTyOpParen () then
            let
              val () = advance ()
              val q = case !cur of
                        T.VARSYM s => if isStar s then starType s else q0 s
                      | T.CONSYM s => q0 s
                      | T.QVARSYM (q, s) => {qual = q, name = s}
                      | T.QCONSYM (q, s) => {qual = q, name = s}
                      | _ => expected ("an operator", "in parentheses")
            in
              advance (); advance (); mkT s (A.TCon (mkName s q))
            end
          else
          (advance ();
           inside (fn () =>
           case !cur of
             T.RPAREN => (advance (); mkT s (A.TCon (mkName s (q0 "()"))))
           | T.RARROW =>
               (advance (); expect (T.RPAREN, "after `(->`"); mkT s (A.TCon (mkName s (q0 "(->)"))))
           | T.COMMA => let val n = commaTuple () in mkT s (A.TCon (mkName s (q0 n))) end
           | _ =>
               let val t = polyty ()
               in
                 case !cur of
                   T.RPAREN => (advance (); mkT s (A.TParen t))
                 (* KindSignatures: `(t :: k)`, `t` of the kind `k`; without
                    it refused with D11's hint *)
                 | T.DCOLON =>
                     if on HsLanguage.KindSignatures then
                       (advance ();
                        let val k = kind ()
                        in expect (T.RPAREN, "after a kind signature"); mkT s (A.TSig (t, k)) end)
                     else expectedOr ("`,` or `)`", "in a type in parentheses",
                                      fn _ => SOME (HsLanguage.One "KindSignatures"))
                 | T.COMMA =>
                     let
                       fun more acc =
                         case !cur of
                           T.COMMA => (advance (); more (ty () :: acc))
                         | T.RPAREN => (advance (); List.rev acc)
                         | _ => expected ("`,` or `)`", "in a tuple type")
                     in
                       mkT s (A.TTuple (more [t]))
                     end
                 (* `(forall a. t)` without ExplicitForAll: `forall` a type
                    variable, and the `.` after the type it begins left
                    unread, with the hint (D11, M26) *)
                 | T.VARSYM "." =>
                     let
                       fun headForall (A.T (_, A.TApp (f, _))) = headForall f
                         | headForall (A.T (_, A.TVar (A.Name (_, {name = "forall", ...})))) = true
                         | headForall _ = false
                     in
                       expectedOr ("`,` or `)`", "in a type in parentheses",
                                   fn _ => if headForall t then SOME (HsLanguage.One "RankNTypes") else NONE)
                     end
                 | _ => expected ("`,` or `)`", "in a type in parentheses")
               end))
      | _ => expected ("a type", "")
    end

  (* in a module of Haskell 2010, the name of GHC's that would allow what
     is refused (M22); one of 98 told as before *)
  fun allows name =
    if HsLanguage.edition (!language) = HsLanguage.Haskell2010 then ", which " ^ name ^ " allows" else ""

  (* Is the type a class assertion? The Report's `class` is `qtycls tyvar`
     or `qtycls (tyvar atype ...)`; `simpleclass` the first alone, in the
     context of a class or an instance declaration. *)
  (* the number of types a class assertion applies its class to, ~1 where
     it is no class applied; and those types *)
  fun classArgs (A.T (_, A.TApp (f, _))) = (case classArgs f of ~1 => ~1 | n => n + 1)
    | classArgs (A.T (_, A.TCon _)) = 0
    | classArgs _ = ~1
  fun argsOf (A.T (_, A.TApp (f, arg)), acc) = argsOf (f, arg :: acc)
    | argsOf (_, acc) = acc
  fun headVar (A.T (_, A.TVar _)) = true
    | headVar (A.T (_, A.TApp (h, _))) = headVar h
    | headVar _ = false
  (* an argument Haskell 98 allows: a variable, or outside a class's and an
     instance's context a variable applied, in parentheses *)
  fun plainArg simple (A.T (_, A.TVar _)) = true
    | plainArg simple (A.T (_, A.TParen (t as A.T (_, A.TApp _)))) = not simple andalso headVar t
    | plainArg simple (A.T (_, A.TSig (t, _))) = plainArg simple t
    | plainArg _ _ = false

  fun checkClass simple (t0 as A.T (a, x)) =
    let
      val cls = case x of A.TApp (A.T (_, A.TCon (A.Name (_, q))), _) => " (`" ^ A.nameText q ^ "`)" | _ => ""
      val n = classArgs t0
    in
      (* MultiParamTypeClasses: a class of several types, each a
         variable's, or any under FlexibleContexts *)
      if n >= 2 then
        if not (on HsLanguage.MultiParamTypeClasses) then
          failAt (a, hinted ("a context that is not class assertions, a class applied to a type variable",
                             HsLanguage.One "MultiParamTypeClasses"))
        else if on HsLanguage.FlexibleContexts orelse List.all (plainArg simple) (argsOf (t0, [])) then ()
        else
          failAt (a, hinted ("a class assertion on types other than type variables" ^ cls ^ ", which FlexibleContexts allows",
                             HsLanguage.One "FlexibleContexts"))
      (* FlexibleContexts: a class at any type *)
      else if n = 1 andalso on HsLanguage.FlexibleContexts then ()
      else checkClass98 simple (a, x, cls)
    end

  (* a refusal of a context 98 does not allow, with D11's hint: what would
     allow it, FlexibleContexts, and a class of several parameters
     MultiParamTypeClasses *)
  and checkClass98 simple (a, x, cls) =
    let
      val flexibleContexts = HsLanguage.One "FlexibleContexts"
      val other = case x of
                    A.TApp (A.T (_, A.TApp _), _) => HsLanguage.One "MultiParamTypeClasses"
                  | _ => flexibleContexts
      fun flexible (at, msg) = failAt (at, hinted (msg ^ cls ^ allows "FlexibleContexts", flexibleContexts))
    in
      case x of
        A.TApp (A.T (_, A.TCon _), A.T (_, A.TVar _)) => ()
      (* KindSignatures: a variable with its kind, `(a :: k)` *)
      | A.TApp (A.T (_, A.TCon _), A.T (_, A.TSig (A.T (_, A.TVar _), _))) => ()
      | A.TApp (A.T (_, A.TCon _), A.T (pa, A.TParen t)) =>
          if simple then
            flexible (pa, "a class assertion on other than a type variable, in the context of a class or an instance declaration")
          else
            (case t of
               A.T (_, A.TApp _) =>
                 if headVar t then () else flexible (pa, "a class assertion on a type that a type variable does not head")
             | _ => flexible (pa, "a class assertion on a type that is neither a type variable nor one applied"))
      | A.TApp (A.T (_, A.TCon _), A.T (pa, _)) =>
          if simple then
            flexible (pa, "a class assertion on other than a type variable, in the context of a class or an instance declaration")
          else flexible (pa, "a class assertion on a type that is neither a type variable nor one applied, in parentheses")
      | _ => failAt (a, hinted ("a context that is not class assertions, a class applied to a type variable", other))
    end

  (* A sequence of one constructor's operator seen as its application,
     `op l r`, so that the parser's checks of a context, an instance head
     and a result of GADT syntax read it as they read one written prefix
     (TypeOperators); one of several operators refused there, as before
     fixity no check can read it; any other type as it is. *)
  fun opView (t as A.T (a, x)) =
    case x of
      A.TSeq [A.TA l, A.TO (A.ConOp n), A.TA r] => A.T (a, A.TApp (A.T (a, A.TApp (A.T (a, A.TCon n), l)), r))
    | A.TSeq [_, A.TO (A.VarOp (A.Name (na, _))), _] =>
        failAt (na, "a type variable as an operator where a class or a type constructor is wanted")
    | A.TSeq _ => failAt (a, "operators of several kinds in a context, an instance head or a result of GADT syntax, " ^
                             "which rhc reads before fixity: put each operator's arguments in parentheses")
    | _ => t

  fun checkContext simple (t as A.T (a, x)) =
    case x of
      A.TCon (A.Name (_, {qual = "", name = "()"})) => ()
    | A.TParen (t' as A.T (_, A.TApp _)) => checkClass simple t'
    | A.TParen (t' as A.T (_, A.TSeq _)) => checkClass simple (opView t')
    | A.TSeq _ => checkClass simple (opView t)
    | A.TTuple ts => List.app (checkClass simple o opView) ts
    | A.TApp _ => checkClass simple t
    | _ => failAt (a, "a context that is not class assertions, a class applied to a type variable")

  val () = checkNested := checkContext false

  (* [context =>] type *)
  fun ctype () : A.ty option * A.ty =
    let val t = ty ()
    in
      case !cur of
        T.DARROW => (checkContext false t; advance (); let val r = polyty () in (SOME t, r) end)
      | _ => (NONE, t)
    end

  (* [forall tyvar ... .] [context =>] type: a signature's type, its
     `forall` under ExplicitForAll (M24), the context then inside it;
     without the name `forall` is a type variable, and a `.` after the type
     it begins is left unread, with the hint (D11) *)
  fun sigtype () : A.ty option * A.ty =
    case !cur of
      T.VARID "forall" =>
        if not (on HsLanguage.ExplicitForAll) then
          let val r = ctype ()
          in if !cur = T.VARSYM "." then leave (HsLanguage.One "ExplicitForAll") else (); r end
        else
          let
            val s = mark ()
            val bs = forallBinders ()
            val (c, t) = ctype ()
          in
            (NONE, mkT s (A.TForall (bs, c, t)))
          end
    | _ => ctype ()

  (* ---- patterns ---- *)

  fun startsApat t =
    case t of
      T.VARID _ => true | T.CONID _ => true | T.QCONID _ => true
    | T.INTEGER _ => true | T.FLOAT _ => true | T.CHAR _ => true | T.STRING _ => true
    | T.UNDERSCORE => true | T.LPAREN => true | T.LBRACKET => true | T.TILDE => true
    | T.BANG => true
    | _ => false

  (* a `-` of 3.4's negation; under LexicalNegation only the lexer's
     `PREFIXMINUS` is *)
  fun isMinus t = case t of T.VARSYM "-" => not (!lexicalNeg) | _ => false

  (* NumDecimals' integer of a floating literal's text: where its exponent,
     less its fraction's digits, is -100 to 100 and its value integral, as
     GHC's renamer has it (`GHC/Rename/Pat.hs`, generalizeOverLitVal) *)
  fun numDecimal text =
    let
      val {negative, mantissa, exponent, binary} = T.floating text
      val base = IntInf.fromInt (if binary then 2 else 10)
      fun signed v = if negative then IntInf.~ v else v
    in
      if IntInf.< (exponent, IntInf.fromInt ~100) orelse IntInf.> (exponent, IntInf.fromInt 100) then NONE
      else if IntInf.>= (exponent, IntInf.fromInt 0) then
        SOME (signed (IntInf.* (mantissa, IntInf.pow (base, IntInf.toInt exponent))))
      else
        let val d = IntInf.pow (base, IntInf.toInt (IntInf.~ exponent))
        in if IntInf.mod (mantissa, d) = IntInf.fromInt 0 then SOME (signed (IntInf.div (mantissa, d))) else NONE end
    end

  fun literal ctx : A.lit =
    let
      val m = mark ()
      val l =
        case !cur of
          T.INTEGER (n, s) => A.LInt (n, s)
        | T.FLOAT s =>
            (case if !numDecimals then numDecimal s else NONE of
               SOME n => A.LInt (n, s)
             | NONE => A.LFloat s)
        | T.CHAR (c, s) => A.LChar (c, s)
        | T.STRING (cs, s) => A.LString (cs, s)
        | _ => expected ("a literal", ctx)
    in
      advance (); A.Lit (ann m, l)
    end

  fun commaList (item, close, ctx) =
    let
      fun more acc =
        case !cur of
          T.COMMA => (advance (); more (item () :: acc))
        | t => if t = close then (advance (); List.rev acc) else expected ("`,` or `" ^ T.show close ^ "`", ctx)
    in
      more [item ()]
    end

  (* a record's `..`, at it, the last of its fields (RecordWildCards):
     the node owns the token, and the name `..` has the node's span *)
  fun dotdot (node, what) =
    let
      val m = mark ()
      val () = advance ()
      val a = ann m
    in
      if !cur = T.RBRACE then () else expected ("`}`", "after the `..` of " ^ what ^ ", its last field");
      (A.Name ({span = spanOf a, toks = []}, q0 ".."), node a)
    end

  (* the parser's state, kept to read the tokens again another way *)
  fun save () = (L.save (), !seq, !pending, !trace)
  fun restore (m, k, p, t) = (L.restore m; seq := k; pending := p; trace := t)

  (* the expression parser, for a view pattern's expression: the patterns'
     knot is tied before the expressions' *)
  val expHook : (unit -> A.exp) ref = ref (fn () => raise Fail "HsParser: no expression parser")

  fun fieldPats s q =
    (* at its { *)
    let
      val () = if on HsLanguage.TraditionalRecordSyntax then () else noRecords "a record pattern"
      val () = advance ()
      fun fld () =
        case !cur of
          T.DOTDOT =>
            if on HsLanguage.RecordWildCards then dotdot (fn a => A.P (a, A.PRecWild), "a record pattern")
            else expectedOr ("a variable", "as a field of a record pattern", fn _ => SOME (HsLanguage.One "RecordWildCards"))
        | _ =>
            let val f = qvar "as a field of a record pattern"
            in
              if on HsLanguage.NamedFieldPuns andalso (!cur = T.COMMA orelse !cur = T.RBRACE) then (f, mkP (mark ()) A.PPun)
              else (expectOr (T.EQUALS, "after a field of a record pattern", punned); (f, toPat true (viewPat lseq)))
            end
      val fs =
        case !cur of
          T.RBRACE => (advance (); [])
        | _ => commaList (fld, T.RBRACE, "in a record pattern")
    in
      mkP s (A.PRec (q, fs))
    end

  and apat () : A.pat =
    let val s = mark ()
    in
      case !cur of
        T.VARID v =>
          (advance ();
           let val n = mkName s (q0 v)
           in
             case !cur of
               T.AT => (advance (); let val p = apat () in mkP s (A.PAs (n, p)) end)
             | _ => mkP s (A.PVar n)
           end)
      | T.CONID c => (advance (); conPat s (mkName s (q0 c)))
      | T.QCONID (q, c) => (advance (); conPat s (mkName s {qual = q, name = c}))
      | T.UNDERSCORE => (advance (); mkP s A.PWild)
      | T.TILDE => (advance (); let val p = apat () in mkP s (A.PLazy p) end)
      (* a bang pattern, `!` a prefix occurrence under BangPatterns (the
         lexer's BANG) *)
      | T.BANG => (advance (); let val p = apat () in mkP s (A.PBang p) end)
      | T.LBRACKET =>
          (advance ();
           case !cur of
             T.RBRACKET => (advance (); mkP s (A.PCon (mkName s (q0 "[]"), [])))
           | _ => mkP s (A.PList (commaList (fn () => viewPat lseq, T.RBRACKET, "in a list pattern"))))
      | T.LPAREN =>
          (advance ();
           case !cur of
             T.RPAREN => (advance (); mkP s (A.PCon (mkName s (q0 "()"), [])))
           | T.COMMA => let val n = commaTuple () in mkP s (A.PCon (mkName s (q0 n), [])) end
           | T.VARSYM v =>
               (case L.peek 0 of
                  T.RPAREN => (advance (); advance (); mkP s (A.PVar (mkName s (q0 v))))
                | _ => parenPat s)
           | T.CONSYM c =>
               (case L.peek 0 of
                  T.RPAREN => (advance (); advance (); conPat s (mkName s (q0 c)))
                | _ => parenPat s)
           | T.QCONSYM (q, c) =>
               (case L.peek 0 of
                  T.RPAREN => (advance (); advance (); conPat s (mkName s {qual = q, name = c}))
                | _ => parenPat s)
           | T.COLON =>
               (case L.peek 0 of
                  T.RPAREN => (advance (); advance (); conPat s (mkName s (q0 ":")))
                | _ => parenPat s)
           | _ => parenPat s)
      | T.INTEGER _ => let val l = literal "" in mkP s (A.PLit l) end
      | T.FLOAT _ => let val l = literal "" in mkP s (A.PLit l) end
      | T.CHAR _ => let val l = literal "" in mkP s (A.PLit l) end
      | T.STRING _ => let val l = literal "" in mkP s (A.PLit l) end
      | _ => expectedOr ("a pattern", "", bangWanted)
    end

  and conPat s n =
    case !cur of
      T.LBRACE => fieldPats s n
    | _ => mkP s (A.PCon (n, []))

  (* a pattern in parentheses, or a tuple's: under ScopedTypeVariables
     with a signature, `p :: t` (M24) *)
  and sigPat () =
    let
      val s = mark ()
      val p = lseq ()
    in
      case !cur of
        T.DCOLON =>
          if on HsLanguage.ScopedTypeVariables then (advance (); let val t = inside ty in mkP s (A.PSig (p, t)) end)
          else p
      | _ => p
    end

  (* the name a `->` after a pattern in parentheses or a tuple's wants *)
  and viewWanted t = case t of T.RARROW => SOME (HsLanguage.One "ViewPatterns") | _ => NONE

  (* `(e -> p)`, a view pattern (ViewPatterns), where `read` reads a
     pattern: a pattern is tried first, and failing it, or with `->`
     after it, the stream goes back and an expression is read *)
  and viewPat read : A.pat =
    if not (on HsLanguage.ViewPatterns) then read ()
    else
      let
        val s = mark ()
        val st = save ()
        val tried = (SOME (read ()) handle HsSource.Error _ => NONE)
        fun view () =
          let
            val e = !expHook ()
            val () = expect (T.RARROW, "after the expression of a view pattern")
            val p = viewPat read
          in
            mkP s (A.PView (e, p))
          end
      in
        case tried of
          SOME p => if !cur = T.RARROW then (restore st; view ()) else p
        | NONE =>
            (restore st;
             (* neither: what the pattern's reading said *)
             (view () handle HsSource.Error _ => (restore st; read ())))
      end

  and parenPat s =
    let val p = viewPat sigPat
    in
      case !cur of
        T.RPAREN => (advance (); mkP s (A.PParen p))
      | T.COMMA =>
          let
            fun more acc =
              case !cur of
                T.COMMA => (advance (); more (viewPat sigPat :: acc))
              | T.RPAREN => (advance (); List.rev acc)
              | _ => expectedOr ("`,` or `)`", "in a tuple pattern", fn t => case patSigned t of NONE => viewWanted t | h => h)
          in
            mkP s (A.PTuple (more [p]))
          end
      | t =>
          if (t = T.SEMI orelse t = T.VSEMI) andalso on HsLanguage.OrPatterns then
            (* `(p1; ...; pn)`, an or-pattern (OrPatterns): its `;` maybe
               layout's, as GHC's grammar has it *)
            let
              fun more acc =
                case !cur of
                  T.SEMI => (advance (); more (viewPat sigPat :: acc))
                | T.VSEMI => (advance (); more (viewPat sigPat :: acc))
                | T.RPAREN => (advance (); List.rev acc)
                | _ => expected ("`;` or `)`", "in an or-pattern")
            in
              mkP s (A.POr (more [p]))
            end
          else
            expectedOr ("`,` or `)`", "in a pattern in parentheses",
                        fn T.SEMI => SOME (HsLanguage.One "OrPatterns") | T.VSEMI => SOME (HsLanguage.One "OrPatterns")
                         | t => (case patSigned t of NONE => viewWanted t | h => h))
    end

  (* an operand: - and a numeric literal, or a run of apats *)
  and operand () : A.pat =
    let val s = mark ()
    in
      if isMinus (!cur) then
        (advance ();
         case !cur of
           T.INTEGER _ => let val l = literal "" in mkP s (A.PNegLit l) end
         | T.FLOAT _ => let val l = literal "" in mkP s (A.PNegLit l) end
         | _ => expected ("a number after `-`", "in a pattern"))
      else
        let
          val a = apat ()
          fun run acc = if startsApat (!cur) then run (apat () :: acc) else List.rev acc
        in
          case run [a] of
            [x] => x
          | xs => mkP s (A.PJux xs)
        end
    end

  and lseq () : A.pat =
    let
      val s = mark ()
      val a = operand ()
      fun loop acc =
        if isOpTok (!cur) then
          (case takeQop () of
             SOME oper => let val b = operand () in loop (A.PA b :: A.PO oper :: acc) end
           | NONE => List.rev acc)
        else List.rev acc
    in
      case loop [A.PA a] of
        [A.PA x] => x
      | items => mkP s (A.PSeq items)
    end

  (* The check that makes a relaxed pattern one of the Report's. `nk` says
     whether this is the level `pat`, where `var + integer` is. *)
  and toPat (nk : bool) (A.P (sp, x)) : A.pat =
    case x of
      A.PJux (A.P (ca, A.PCon (q, [])) :: args) => A.P (absorb (sp, toksOf ca), A.PCon (q, List.map (toPat false) args))
    | A.PJux (A.P (_, A.PVar (A.Name (na, {name, ...}))) :: _) =>
        failAt (na, "in a pattern, the variable `" ^ name ^ "` applied to arguments: only a constructor can be")
    | A.PJux _ => failAt (sp, "in a pattern, arguments applied to something other than a constructor")
    | A.PSeq [A.PA (A.P (va, A.PVar v)), A.PO (A.VarOp (A.Name (pa, {qual = "", name = "+"}))),
              A.PA (A.P (ka, A.PLit (k as A.Lit (_, A.LInt (kv, ktext)))))] =>
        if not nk then failAt (sp, "an n+k pattern where only an atomic pattern or a constructor's may stand")
        (* Haskell 2010 removed them (its preface), and -XNoNPlusKPatterns turns them off *)
        else if not (on HsLanguage.NPlusKPatterns) then
          failAt (sp, hinted (case HsLanguage.edition (!language) of
                                HsLanguage.Haskell2010 => "an n+k pattern, which Haskell 2010 does not have (NPlusKPatterns " ^
                                                          "is off)"
                              | HsLanguage.Haskell98 => "an n+k pattern, with NPlusKPatterns turned off",
                              HsLanguage.One "NPlusKPatterns"))
        (* 3.17.2's positive integer literal, over the grammar's integer (R15, as Hugs) *)
        else if IntInf.<= (kv, IntInf.fromInt 0) then
          failAt (ka, "an n+k pattern's k is a positive integer literal (3.17.2), and " ^
                      (if kv = IntInf.fromInt 0 then "0" else ktext) ^ " is not")
        else A.P (absorb (sp, mergeToks (toksOf va, mergeToks (toksOf pa, toksOf ka))), A.PNPlusK (v, k))
    | A.PSeq items =>
        A.P (sp, A.PSeq (List.map
          (fn A.PA p => A.PA (toPat false p)
            | A.PO (oper as A.ConOp _) => A.PO oper
            | A.PO (A.VarOp (A.Name (na, q))) =>
                failAt (na, "the variable operator `" ^ A.nameText q ^ "` in a pattern: only a constructor operator can stand there"))
          items))
    | A.PParen p => A.P (sp, A.PParen (toPat true p))
    | A.PTuple ps => A.P (sp, A.PTuple (List.map (toPat true) ps))
    | A.PList ps => A.P (sp, A.PList (List.map (toPat true) ps))
    | A.PAs (v, p) => A.P (sp, A.PAs (v, toPat false p))
    | A.PLazy p => A.P (sp, A.PLazy (toPat false p))
    | A.PBang p => A.P (sp, A.PBang (toPat false p))
    | A.PRec (c, fs) => A.P (sp, A.PRec (c, fs))
    | A.PSig (p, t) => A.P (sp, A.PSig (toPat true p, t))
    | A.PView (e, p) => A.P (sp, A.PView (e, toPat true p))
    | A.POr ps => A.P (sp, A.POr (List.map (toPat true) ps))
    | _ => A.P (sp, x)

  fun pat () = toPat true (lseq ())

  (* ---- declarations and expressions: one knot ---- *)

  datatype lhs = LFun of A.funlhs | LPat of A.pat

  (* What a left-hand side, read as a relaxed pattern, is. *)
  fun classify (p as A.P (pa, x)) : lhs =
    case x of
      A.PSeq items =>
        let
          fun split ([], _) = NONE
            | split (A.PO (oper as A.VarOp (A.Name (na, {qual, ...}))) :: rest, acc) =
                if qual = "" then SOME (List.rev acc, oper, rest)
                else failAt (na, "a qualified operator on the left of a definition: it cannot be defined here")
            | split (i :: rest, acc) = split (rest, i :: acc)
          fun spanOfItem (A.PA (A.P (a, _))) = a
            | spanOfItem (A.PO (A.VarOp (A.Name (a, _)))) = a
            | spanOfItem (A.PO (A.ConOp (A.Name (a, _)))) = a
          fun side [A.PA a] = toPat false a
            | side items = toPat false (A.P (joinAnn (spanOfItem (hd items), spanOfItem (List.last items)), A.PSeq items))
        in
          case split (items, []) of
            NONE => LPat (toPat false p)
          | SOME (l, oper, r) => LFun (A.F (pa, A.FInfix (side l, oper, side r)))
        end
    | A.PJux (A.P (va, A.PVar f) :: args) => LFun (A.F (absorb (pa, toksOf va), A.FPrefix (f, List.map (toPat false) args)))
    | A.PJux (A.P (qa, A.PParen inner) :: args) =>
        (case classify inner of
           LFun l => LFun (A.F (absorb (pa, toksOf qa), A.FParen (l, List.map (toPat false) args)))
         | LPat _ => failAt (qa, "a pattern applied to arguments on the left of a definition"))
    | _ => LPat (toPat false p)

  fun startsExp t =
    case t of
      T.VARID _ => true | T.QVARID _ => true | T.CONID _ => true | T.QCONID _ => true
    | T.INTEGER _ => true | T.FLOAT _ => true | T.CHAR _ => true | T.STRING _ => true
    | T.LPAREN => true | T.LBRACKET => true
    | T.LET => true | T.IF => true | T.CASE => true | T.DO _ => true | T.BACKSLASH => true
    | T.VARSYM "-" => true | T.PREFIXMINUS => true
    | _ => false

  fun startsAexp t =
    case t of
      T.VARID _ => true | T.QVARID _ => true | T.CONID _ => true | T.QCONID _ => true
    | T.INTEGER _ => true | T.FLOAT _ => true | T.CHAR _ => true | T.STRING _ => true
    | T.LPAREN => true | T.LBRACKET => true | T.PREFIXMINUS => true
    | _ => false

  fun startsDecl t =
    startsApat t orelse isMinus t orelse
    (case t of T.INFIX => true | T.INFIXL => true | T.INFIXR => true | _ => false)

  fun startsAlt t = startsApat t orelse isMinus t

  (* an alternative of `\cases`, which may have no pattern (LambdaCase) *)
  fun startsCasesAlt t = startsApat t orelse t = T.RARROW orelse t = T.BAR

  fun startsStmt t = startsExp t orelse (case t of T.UNDERSCORE => true | T.TILDE => true | T.BANG => true | _ => false)

  (* A block, its items each read by `item` once the next token can begin
     one. `what` names an item and `whose` the block, for a message. *)
  fun block (what : string, whose : string, starts : T.token -> bool, item : unit -> 'a) : 'a list =
    let
      fun items acc =
        case !cur of
          T.SEMI => (advance (); items acc)
        | T.VSEMI => (advance (); items acc)
        | t =>
            if starts t then
              let val x = item ()
              in
                case !cur of
                  T.SEMI => items (x :: acc)
                | T.VSEMI => items (x :: acc)
                | _ => List.rev (x :: acc)
              end
            else List.rev acc
    in
      case !cur of
        T.LBRACE =>
          (advance ();
           let val xs = items []
           in
             case !cur of
               T.RBRACE => (advance (); xs)
             | _ => expectedOr ("`;` or `}`", "after " ^ what ^ " in " ^ whose, leftUnread)
           end)
      | T.VLBRACE =>
          (advance ();
           let val xs = items []
           in
             case !cur of
               T.VRBRACE => (advance (); xs)
             | _ =>
                 if L.closeImplicit () then (noteClose (); xs)
                 else expectedOr ("the end of the layout block", "of " ^ whose, leftUnread)
           end)
      | _ => expected (whose, "")
    end

  fun exp () : A.exp =
    let
      val s = mark ()
      val e = opExp ()
    in
      case !cur of
        T.DCOLON => (advance (); let val (c, t) = sigtype () in mkE s (A.ESig (e, c, t)) end)
      | _ => e
    end

  and seqItems (allowTrailing : bool) : A.expitem list * A.qop option =
    let
      fun operandAt acc =
        if isMinus (!cur) then (advance (); operand2 (A.ENeg :: acc))
        else operand2 acc
      and operand2 acc = let val e = exp10 () in afterOperand (A.EA e :: acc) end
      and afterOperand acc =
        if isOpTok (!cur) then
          (case takeQop () of
             SOME oper =>
               (case !cur of
                  T.RPAREN =>
                    if allowTrailing then (List.rev acc, SOME oper)
                    else expected ("an expression", "after an operator")
                | _ => operandAt (A.EO oper :: acc))
           | NONE => (List.rev acc, NONE))
        else
          case !cur of
            T.BANG => fail bangInExp
          | _ => (List.rev acc, NONE)
    in
      operandAt []
    end

  and seqToExp s (items : A.expitem list) =
    case items of
      [A.EA e] => e
    | _ => mkE s (A.ESeq items)

  and opExp () : A.exp =
    let
      val s = mark ()
      val (items, _) = seqItems false
    in
      seqToExp s items
    end

  and exp10 () : A.exp =
    let val s = mark ()
    in
      case !cur of
        T.BACKSLASH =>
          (advance ();
           case !cur of
             T.CASE =>
               if on HsLanguage.LambdaCase then
                 (advance ();
                  let val alts = block ("an alternative", "the alternatives of `\\case`", startsAlt, alt)
                  in
                    if null alts then noAlternatives (s, "a `\\case` with no alternatives") else ();
                    mkE s (A.ELamCase alts)
                  end)
               else lambda s
           | T.VARID "cases" =>
               if on HsLanguage.LambdaCase then
                 (advance ();
                  let
                    val alts = block ("an alternative", "the alternatives of `\\cases`", startsCasesAlt, casesAlt)
                    fun arity (A.Alt (_, A.P (_, A.PJux ps), _)) = length ps
                      | arity _ = 0
                  in
                    case alts of
                      [] => failFrom (s, "a `\\cases` with no alternatives")
                    | first :: rest =>
                        case List.find (fn b => arity b <> arity first) rest of
                          SOME (b as A.Alt (ba, _, _)) =>
                            failAt (ba, "the alternatives of a `\\cases` have different numbers of patterns: " ^
                                        Int.toString (arity first) ^ " and " ^ Int.toString (arity b))
                        | NONE => mkE s (A.ELamCases alts)
                  end)
               else lambda s
           | _ => lambda s)
      | T.LET =>
          (advance ();
           let val ds = decls ("a declaration", "a `let` block")
           in
             expect (T.IN, "after the declarations of `let`");
             let val b = exp () in mkE s (A.ELet (ds, b)) end
           end)
      | T.IF =>
          let
            (* `if |`, or `if {` of explicit braces, a multi-way `if` where
               MultiWayIf allows it, the language asked only there; layout
               opens the context of its guards at the `|`, before the `|` is
               read *)
            val multi =
              case L.peek 0 of
                T.BAR => if on HsLanguage.MultiWayIf then (L.openIf (); true) else false
              | T.LBRACE => on HsLanguage.MultiWayIf
              | _ => false
          in
           advance ();
           if multi then multiIf s
           else
           let
             (* DoAndIfThenElse (Haskell 2010's 3.6, `if exp [;] then exp [;]
                else exp`): a semicolon before `then` or `else`, written or
                layout's, in any block a conditional is in (N13); refused
                with its hint where the module lacks it (2010's 3.14) *)
             fun semi t = if on HsLanguage.DoAndIfThenElse andalso semiBefore t (!cur) then advance () else ()
             fun lacks t tok = if lacking HsLanguage.DoAndIfThenElse andalso semiBefore t tok
                               then SOME (HsLanguage.One "DoAndIfThenElse") else NONE
             (* `if |`, a multi-way `if`, which MultiWayIf allows *)
             val () = if !cur = T.BAR then expectedOr ("an expression", "", fn _ => SOME (HsLanguage.One "MultiWayIf"))
                      else ()
             val c = exp ()
             val () = semi T.THEN
             val () = expectOr (T.THEN, "after the condition of `if`", lacks T.THEN)
             val a = exp ()
             val () = semi T.ELSE
             val () = expectOr (T.ELSE, "after the `then` branch of `if`", lacks T.ELSE)
             val b = exp ()
           in
             mkE s (A.EIf (c, a, b))
           end
          end
      | T.CASE =>
          (advance ();
           let
             val e = exp ()
             val () = expect (T.OF, "after the scrutinee of `case`")
             val alts = block ("an alternative", "the alternatives of `case`", startsAlt, alt)
           in
             if null alts then noAlternatives (s, "a `case` with no alternatives") else ();
             mkE s (A.ECase (e, alts))
           end)
      (* `do`, and `M.do`, whose operations are `M`'s (QualifiedDo) *)
      | T.DO q =>
          (advance ();
           let val ss = doStmts s
           in mkE s (case q of NONE => A.EDo ss | SOME m => A.EQualDo (m, ss)) end)
      | _ => fexp ()
    end

  (* a `do` block's statements, after its `do`, the last an expression *)
  and doStmts s =
    let val ss = block ("a statement", "a `do` block", startsStmt, stmt)
    in
      (case List.rev ss of
         A.S (_, A.SExp _) :: _ => ()
       | A.S (a, A.SLet _) :: _ => failAt (a, "the last statement of a `do` block is a `let`, not an expression")
       | A.S (a, A.SBind _) :: _ => failAt (a, "the last statement of a `do` block is a binding `<-`, not an expression")
       | [] => failFrom (s, "a `do` block with no statements"));
      ss
    end

  (* a `case` or `\case` of no alternatives, which EmptyCase allows; its
     refusal hinted where the module lacks it *)
  and noAlternatives (s, what) =
    if on HsLanguage.EmptyCase then () else failFrom (s, hinted (what, HsLanguage.One "EmptyCase"))

  (* `if | g1 -> e1 | g2 -> e2`, after its `if` (MultiWayIf): the guards
     in braces, or in the context layout opened at the first `|`, which
     ends by layout or by parse-error(t), as `block`'s does *)
  and multiIf s =
    let
      val explicit = !cur = T.LBRACE
      val () = if explicit then advance () else ()
      fun gds acc =
        case !cur of
          T.BAR => gds (guardWith (T.RARROW, "a multi-way `if`") :: acc)
        | _ => List.rev acc
      val gs = gds []
      val () = if null gs then expected ("`|`", "after `if`") else ()
      val () =
        if explicit then expect (T.RBRACE, "after the guards of a multi-way `if`")
        else
          case !cur of
            T.VRBRACE => advance ()
          | _ => if L.closeIf () then noteClose () else ()
    in
      mkE s (A.EMultiIf gs)
    end

  (* a lambda, after its `\` *)
  and lambda s =
    let
      fun pats acc = if startsApat (!cur) then pats (toPat false (apat ()) :: acc) else List.rev acc
      val ps = pats []
    in
      if null ps then expectedOr ("a pattern", "after the `\\` of a lambda",
                                  fn T.CASE => SOME (HsLanguage.One "LambdaCase") | t => bangWanted t)
      else ();
      expect (T.RARROW, "after the patterns of a lambda");
      let val b = exp () in mkE s (A.ELam (ps, b)) end
    end

  (* an alternative of `\cases`: its patterns, as one `PJux`, and its
     right-hand side (LambdaCase) *)
  and casesAlt () : A.alt =
    let
      val s = mark ()
      val ps = mark ()
      fun pats acc = if startsApat (!cur) then pats (toPat false (apat ()) :: acc) else List.rev acc
      val p = mkP ps (A.PJux (pats []))
      val r = rhsWith (T.RARROW, "an alternative")
    in
      A.Alt (ann s, p, r)
    end

  and fexp () =
    let
      val s = mark ()
      (* what reaches to the right is no argument but in parentheses *)
      fun open' t =
        case t of
          T.BACKSLASH => SOME "a lambda" | T.LET => SOME "a `let` expression" | T.IF => SOME "an `if` expression"
        | T.CASE => SOME "a `case` expression" | T.DO _ => SOME "a `do` block"
        | _ => NONE
      fun loop acc =
        if startsAexp (!cur) then let val a = aexp () in loop (mkE s (A.EApp (acc, a))) end
        else if !cur = T.AT andalso on HsLanguage.TypeApplications then loop (typeArg (s, acc))
        else
          case open' (!cur) of
            SOME what =>
              if on HsLanguage.BlockArguments then let val a = exp10 () in loop (mkE s (A.EApp (acc, a))) end
              else
                fail (hinted (what ^ " as the argument of an application: Haskell 98 wants it in parentheses",
                              HsLanguage.One "BlockArguments"))
          | NONE =>
              (* a type argument, `@` with a space before it and none
                 after, which TypeApplications allows: left unread, with
                 the hint (D11) *)
              (if !cur = T.AT andalso L.currentStart () > L.lastStop () andalso L.nextTight () then
                 leave (HsLanguage.One "TypeApplications")
               else ();
               acc)
    in
      loop (aexp ())
    end

  (* `@t` after an expression, `@` a prefix occurrence, a space before it
     and none after (GHC's proposal 229), `_` for no type (TypeApplications) *)
  and typeArg (s, f) =
    if L.currentStart () <= L.lastStop () then
      fail "`@` right after an expression: a type argument is `f @t`, a space before `@` and none after it"
    else if not (L.nextTight ()) then
      fail "`@` and a space: a type argument is `f @t`, a space before `@` and none after it"
    else
      (advance ();
       case !cur of
         T.UNDERSCORE => (advance (); mkE s (A.ETyApp (f, NONE)))
       | _ => let val t = atype () in mkE s (A.ETyApp (f, SOME t)) end)

  and fbinds () =
    (* at its { *)
    let
      val () = if on HsLanguage.TraditionalRecordSyntax then () else noRecords "a record construction or update"
      val () = advance ()
      fun fld () =
        case !cur of
          T.DOTDOT =>
            if on HsLanguage.RecordWildCards then dotdot (fn a => A.E (a, A.ERecWild), "a record construction")
            else expectedOr ("a variable", "as a field", fn _ => SOME (HsLanguage.One "RecordWildCards"))
        | _ =>
            let val f = qvar "as a field"
            in
              if on HsLanguage.NamedFieldPuns andalso (!cur = T.COMMA orelse !cur = T.RBRACE) then (f, mkE (mark ()) A.EPun)
              else (expectOr (T.EQUALS, "after a field", punned); (f, exp ()))
            end
    in
      case !cur of
        T.RBRACE => (advance (); [])
      | _ => commaList (fld, T.RBRACE, "in the fields of a record")
    end

  and aexp () =
    let
      val s = mark ()
      fun recordSuffix (e as A.E (ea, x)) =
        case !cur of
          T.LBRACE =>
            let val fs = fbinds ()
            in
              case x of
                A.ECon q => recordSuffix (A.E (absorb (ann s, toksOf ea), A.ERecCon (q, fs)))
              | _ =>
                  if null fs then failFrom (s, "a record update with no fields")
                  else if List.exists (fn (_, A.E (_, A.ERecWild)) => true | _ => false) fs then
                    failFrom (s, "a record update with `..`, which stands in a construction or a pattern alone")
                  else recordSuffix (mkE s (A.ERecUpd (e, fs)))
            end
        | _ => e
    in
      recordSuffix (aexp1 ())
    end

  and aexp1 () =
    let val s = mark ()
    in
      case !cur of
        T.VARID v => (advance (); mkE s (A.EVar (mkName s (q0 v))))
      | T.QVARID (q, v) => (advance (); mkE s (A.EVar (mkName s {qual = q, name = v})))
      | T.CONID c => (advance (); mkE s (A.ECon (mkName s (q0 c))))
      | T.QCONID (q, c) => (advance (); mkE s (A.ECon (mkName s {qual = q, name = c})))
      | T.LPAREN => (advance (); parenExp s)
      | T.LBRACKET => (advance (); listExp s)
      | T.INTEGER _ => let val l = literal "" in mkE s (A.ELit l) end
      | T.FLOAT _ => let val l = literal "" in mkE s (A.ELit l) end
      | T.CHAR _ => let val l = literal "" in mkE s (A.ELit l) end
      | T.STRING _ => let val l = literal "" in mkE s (A.ELit l) end
      | T.BANG => fail bangInExp
      (* LexicalNegation's `-x`, tighter than any operator (GHC's
         `PREFIX_MINUS aexp`) *)
      | T.PREFIXMINUS => (advance (); let val e = aexp () in mkE s (A.EPrefixNeg e) end)
      | _ => expected ("an expression", "")
    end

  and parenExp s =
    case !cur of
      T.RPAREN => (advance (); mkE s (A.ECon (mkName s (q0 "()"))))
    | T.COMMA =>
        if not (onlyCommas 0) then
          if on HsLanguage.TupleSections then tupleSection (s, [NONE])
          else
            (* a tuple section, which TupleSections allows: refused where
               commaTuple refuses it, with the hint *)
            let
              fun go () =
                case !cur of
                  T.COMMA => (advance (); go ())
                | _ => expectedOr ("`,` or `)`", "in a tuple constructor", fn _ => SOME (HsLanguage.One "TupleSections"))
            in
              go ()
            end
        else let val n = commaTuple () in mkE s (A.ECon (mkName s (q0 n))) end
    | t =>
        if isOpTok t andalso not (isMinus t andalso (case L.peek 0 of T.RPAREN => false | _ => true)) then
          (* (op), or (op e) *)
          case (t, L.peek 0) of
            (T.BACKQUOTE, _) => rightSection s
          | (_, T.RPAREN) =>
              let
                val q =
                  case t of
                    T.VARSYM v => (q0 v, true) | T.QVARSYM (m, v) => ({qual = m, name = v}, true)
                  | T.CONSYM c => (q0 c, false) | T.QCONSYM (m, c) => ({qual = m, name = c}, false)
                  | _ => (q0 ":", false)
              in
                advance (); advance ();
                let val n = mkName s (#1 q)
                in mkE s (if #2 q then A.EVar n else A.ECon n) end
              end
          | _ => rightSection s
        else
          let
            val s2 = mark ()
            val (items, trailing) = seqItems true
          in
            case trailing of
              SOME oper =>
                let
                  (* the operand ends before the operator, which is read *)
                  val inner =
                    case items of
                      [A.EA e] => e
                    | _ =>
                        let
                          val stop =
                            case List.last items of
                              A.EA e => #stop (A.spanOfExp e)
                            | _ => L.lastStop ()
                        in
                          A.E (annUpTo (s2, stop), A.ESeq items)
                        end
                in
                  expect (T.RPAREN, "to close a left section");
                  mkE s (if on HsLanguage.PostfixOperators then A.EPostfixSec (inner, oper) else A.ELeftSec (inner, oper))
                end
            | NONE =>
                let
                  val e1 = seqToExp s2 items
                  val e =
                    case !cur of
                      T.DCOLON => (advance (); let val (c, ty') = sigtype () in mkE s2 (A.ESig (e1, c, ty')) end)
                    | _ => e1
                in
                  case !cur of
                    T.RPAREN => (advance (); mkE s (A.EParen e))
                  | T.COMMA =>
                      if on HsLanguage.TupleSections then tupleSection (s, [SOME e])
                      else
                        let
                          fun more acc =
                            case !cur of
                              T.COMMA =>
                                (advance ();
                                 (* a tuple section, which TupleSections allows *)
                                 (case !cur of
                                    T.RPAREN => expectedOr ("an expression", "", fn _ => SOME (HsLanguage.One "TupleSections"))
                                  | T.COMMA => expectedOr ("an expression", "", fn _ => SOME (HsLanguage.One "TupleSections"))
                                  | _ => ());
                                 more (exp () :: acc))
                            | T.RPAREN => (advance (); List.rev acc)
                            | _ => expectedOr ("`,` or `)`", "in a tuple", leftUnread)
                        in
                          mkE s (A.ETuple (more [e]))
                        end
                  | _ => expectedOr ("`)`", "to close an expression in parentheses", leftUnread)
                end
          end

  (* whether the tokens from the `k`th after the current one are commas
     up to a `)`: a tuple's constructor, `(,,)` *)
  and onlyCommas k =
    case L.peek k of
      T.COMMA => onlyCommas (k + 1)
    | T.RPAREN => true
    | _ => false

  (* A tuple whose components may be missing, at a comma after the
     components `given`, the last first (TupleSections): a tuple where none
     is missing. *)
  and tupleSection (s, given : A.exp option list) =
    let
      fun comps acc =
        (* at a comma *)
        (advance ();
         case !cur of
           T.COMMA => comps (NONE :: acc)
         | T.RPAREN => (advance (); List.rev (NONE :: acc))
         | _ =>
             let val e = exp ()
             in
               case !cur of
                 T.COMMA => comps (SOME e :: acc)
               | T.RPAREN => (advance (); List.rev (SOME e :: acc))
               | _ => expectedOr ("`,` or `)`", "in a tuple", leftUnread)
             end)
      val cs = comps given
    in
      if List.all isSome cs then mkE s (A.ETuple (List.map valOf cs)) else mkE s (A.ETupleSec cs)
    end

  and rightSection s =
    let val oper = case takeQop () of SOME x => x | NONE => expected ("an operator", "in a section")
    in
      case !cur of
        T.RPAREN => expected ("an expression", "after the operator of a right section")
      | _ =>
          let val e = opExp ()
          in expect (T.RPAREN, "to close a right section"); mkE s (A.ERightSec (oper, e)) end
    end

  and listExp s =
    case !cur of
      T.RBRACKET => (advance (); mkE s (A.ECon (mkName s (q0 "[]"))))
    | _ =>
        let
          val e1 = exp ()
          fun enumEnd e2 =
            (* at its .. *)
            (advance ();
             case !cur of
               T.RBRACKET => (advance (); mkE s (A.EEnum (e1, e2, NONE)))
             | _ =>
                 let val e3 = exp ()
                 in expect (T.RBRACKET, "to close an arithmetic sequence"); mkE s (A.EEnum (e1, e2, SOME e3)) end)
        in
          case !cur of
            T.RBRACKET => (advance (); mkE s (A.EList [e1]))
          | T.DOTDOT => enumEnd NONE
          | T.BAR =>
              (advance ();
               if on HsLanguage.ParallelListComp then
                 let
                   (* the branches, each its qualifiers *)
                   fun branches acc =
                     let
                       fun quals qs =
                         case !cur of
                           T.COMMA => (advance (); quals (stmt () :: qs))
                         | _ => List.rev qs
                       val qs = quals [stmt ()]
                     in
                       case !cur of
                         T.BAR => (advance (); branches (qs :: acc))
                       | T.RBRACKET => (advance (); List.rev (qs :: acc))
                       | _ => expected ("`,`, `|` or `]`", "in the qualifiers of a list comprehension")
                     end
                 in
                   case branches [] of
                     [qs] => mkE s (A.EComp (e1, qs))
                   | bs => mkE s (A.EParComp (e1, bs))
                 end
               else
                 let
                   (* a second branch, which ParallelListComp allows *)
                   fun more acc =
                     case !cur of
                       T.COMMA => (advance (); more (stmt () :: acc))
                     | T.RBRACKET => (advance (); List.rev acc)
                     | _ => expectedOr ("`,` or `]`", "in the qualifiers of a list comprehension",
                                        fn T.BAR => SOME (HsLanguage.One "ParallelListComp") | t => leftUnread t)
                 in
                   mkE s (A.EComp (e1, more [stmt ()]))
                 end)
          | T.COMMA =>
              let
                val () = advance ()
                val e2 = exp ()
              in
                case !cur of
                  T.DOTDOT => enumEnd (SOME e2)
                | T.RBRACKET => (advance (); mkE s (A.EList [e1, e2]))
                | T.COMMA =>
                    let
                      fun more acc =
                        case !cur of
                          T.COMMA => (advance (); more (exp () :: acc))
                        | T.RBRACKET => (advance (); List.rev acc)
                        | _ => expectedOr ("`,` or `]`", "in a list", leftUnread)
                    in
                      mkE s (A.EList (more [e2, e1]))
                    end
                | _ => expectedOr ("`,`, `..` or `]`", "in a list", leftUnread)
              end
          | _ => expectedOr ("`]`", "to close a list", leftUnread)
        end

  (* A statement or a qualifier: `let`, `p <- e` or `e`. The pattern is
     tried first; failing it, or with no `<-` after it, the stream goes
     back and an expression is read. A pattern holds no block, so no
     implicit close happens in the try. *)
  and stmt () : A.stmt = stmtWith exp

  (* a statement, its expressions (but a `let`'s body) read by `expr`: `exp`
     in `do`, a guard's `infixexp` (opExp) in a guard *)
  and stmtWith (expr : unit -> A.exp) : A.stmt =
    let val s = mark ()
    in
      case !cur of
        T.LET =>
          (advance ();
           let val ds = decls ("a declaration", "a `let` block")
           in
             case !cur of
               T.IN =>
                 (advance ();
                  let val b = exp () in mkS s (A.SExp (mkE s (A.ELet (ds, b)))) end)
             | _ => mkS s (A.SLet ds)
           end)
      | t =>
          let
            val canBePat = startsApat t orelse isMinus t
            val st = save ()
            val tried =
              if canBePat then
                ((let
                    val p = lseq ()
                    (* `p :: t <- e` under ScopedTypeVariables (M24);
                       without it the statement is an expression's with a
                       signature, and the `<-` after it is left unread,
                       with the hint (D11) *)
                    val p =
                      case !cur of
                        T.DCOLON =>
                          if on HsLanguage.ScopedTypeVariables then
                            (advance (); let val t = ty () in SOME (mkP s (A.PSig (p, t))) end)
                          else
                            (advance ();
                             ignore (ty ());
                             if !cur = T.LARROW then leave (HsLanguage.One "ScopedTypeVariables") else ();
                             NONE)
                      | _ => SOME p
                  in case (p, !cur) of (SOME p, T.LARROW) => SOME p | _ => NONE end)
                 handle HsSource.Error _ => NONE)
              else NONE
          in
            case tried of
              SOME p =>
                let val q = toPat true p
                in advance (); let val e = expr () in mkS s (A.SBind (q, e)) end end
            | NONE => (restore st; let val e = expr () in mkS s (A.SExp e) end)
          end
    end

  and alt () : A.alt =
    let
      val s = mark ()
      val p = pat ()
      val r = rhsWith (T.RARROW, "an alternative")
    in
      A.Alt (ann s, p, r)
    end

  (* the right-hand side of an equation or of an alternative, which differ
     in the token, `=` or `->` *)
  and rhsWith (sep : T.token, whose : string) : A.rhs =
    let val s = mark ()
    in
      case !cur of
        T.BAR =>
          let
            fun gds acc =
              case !cur of
                T.BAR => gds (guardWith (sep, whose) :: acc)
              | _ => List.rev acc
            val gs = gds []
            val w = maybeWhere ()
          in
            A.Rhs (ann s, A.Guarded (gs, w))
          end
      | t =>
          if t = sep then
            (advance ();
             let
               val e = exp ()
               val w = maybeWhere ()
             in
               A.Rhs (ann s, A.Plain (e, w))
             end)
          (* `foreign import`, a declaration ForeignFunctionInterface
             allows (2010's chapter 8) *)
          else expectedOr ("`" ^ T.show sep ^ "` or a guard", "in " ^ whose,
                           fn T.IMPORT => if lacking HsLanguage.ForeignFunctionInterface
                                          then SOME (HsLanguage.One "ForeignFunctionInterface") else NONE
                            | _ => NONE)
    end

  (* A guard and its expression, `| quals sep e`, at its `|`: of an
     equation, `sep` is `=`, and of an alternative or a multi-way `if`,
     `->` *)
  and guardWith (sep : T.token, whose : string) : A.guard =
    let
      val g = mark ()
      val () = advance ()
      (* Where the arrow is `->`, a type in the guard that took it is read
         again stopping before it: `| let b = not a in b :: Bool -> a`
         (3.13's note). *)
      val st = save ()
      val c =
        if sep <> T.RARROW then guardQuals ()
        else
          case ((let val c = guardQuals () in if !cur = sep then SOME c else NONE end)
                handle HsSource.Error _ => NONE) of
            SOME c => c
          | NONE =>
              (restore st;
               stopArrow := true;
               (guardQuals () before stopArrow := false) handle e => (stopArrow := false; raise e))
      (* a pattern guard's `<-`, or a guard's qualifiers' `,`, which
         PatternGuards allows (2010's 3.13) *)
      val () = expectOr (sep, "after a guard of " ^ whose,
                         fn t => if lacking HsLanguage.PatternGuards andalso (t = T.LARROW orelse t = T.COMMA)
                                 then SOME (HsLanguage.One "PatternGuards") else NONE)
      val e = exp ()
    in
      A.Guard (ann g, c, e)
    end

  (* A guard's qualifiers. Haskell 98's guard is one boolean, an
     `infixexp`, a single `SExp`; where the module's language has
     PatternGuards (Haskell 2010's 3.13), `guard1, ..., guardn`, each
     `pat <- infixexp`, `let decls` or `infixexp`, read as a statement of
     `do` is (the pattern tried first), a `let` whose block no `}` closes
     ending at the `,`, `=` or `->` after it by layout's parse-error(t), as
     `block` does *)
  and guardQuals () : A.stmt list =
    if not (on HsLanguage.PatternGuards) then let val s = mark () val e = opExp () in [mkS s (A.SExp e)] end
    else
      let
        fun more acc =
          case !cur of
            T.COMMA => (advance (); more (guardQual () :: acc))
          | _ => List.rev acc
      in
        more [guardQual ()]
      end

  and guardQual () : A.stmt = stmtWith opExp

  and maybeWhere () =
    case !cur of
      T.WHERE => (advance (); SOME (decls ("a declaration", "a `where` block")))
    | _ => NONE

  and decls (what, whose) : A.decl list = block (what, whose, startsDecl, decl)

  and fixityDecl s =
    let
      val f =
        case !cur of
          T.INFIX => A.Infix | T.INFIXL => A.Infixl | T.INFIXR => A.Infixr
        | _ => expected ("a fixity", "")
      val () = advance ()
      val prec =
        case !cur of
          T.INTEGER (n, text) =>
            if IntInf.> (n, IntInf.fromInt 9) orelse IntInf.< (n, IntInf.fromInt 0) then
              fail ("the precedence `" ^ (if IntInf.< (n, IntInf.fromInt 0) then text else IntInf.toString n) ^
                    "` in a fixity declaration, where a precedence is 0 to 9")
            else SOME (literal "")
        | _ => NONE
      fun oneOp () =
        case !cur of
          T.COLON => fail "`:` in a fixity declaration: its fixity is fixed"
        | _ =>
            case takeQop () of
              SOME (oper as A.VarOp (A.Name (_, {qual = "", ...}))) => oper
            | SOME (oper as A.ConOp (A.Name (_, {qual = "", ...}))) => oper
            | SOME (A.VarOp (A.Name (a, q))) => failAt (a, "the qualified operator `" ^ A.nameText q ^ "` in a fixity declaration")
            | SOME (A.ConOp (A.Name (a, q))) => failAt (a, "the qualified operator `" ^ A.nameText q ^ "` in a fixity declaration")
            | NONE => expected ("an operator", "in a fixity declaration")
      fun more acc =
        case !cur of
          T.COMMA => (advance (); more (oneOp () :: acc))
        | _ => List.rev acc
    in
      mkD s (A.DFixity (f, prec, more [oneOp ()]))
    end

  and decl () : A.decl =
    let val s = mark ()
    in
      case !cur of
        T.INFIX => fixityDecl s
      | T.INFIXL => fixityDecl s
      | T.INFIXR => fixityDecl s
      | _ =>
          let val p = lseq ()
          in
            case !cur of
              T.DCOLON => sigDecl s p
            | T.COMMA => sigDecl s p
            | _ =>
                let
                  val lh = classify p
                  val r = rhsWith (T.EQUALS, "a declaration")
                in
                  case lh of
                    LFun f => mkD s (A.DFun (f, r))
                  | LPat q => mkD s (A.DPat (q, r))
                end
          end
    end

  and sigDecl s (A.P (pa, x)) =
    let
      val v =
        case x of
          A.PVar v => v
        | _ => failAt (pa, "a type signature whose left-hand side is not variables")
      fun more acc =
        case !cur of
          T.COMMA => (advance (); more (var "in a type signature" :: acc))
        | _ => List.rev acc
      val vs = more [v]
      val () = expect (T.DCOLON, "after the variables of a type signature")
      val (c, t) = sigtype ()
    in
      A.D (absorb (ann s, toksOf pa), A.DSig (vs, c, t))
    end

  (* a view pattern's expression (ViewPatterns) *)
  val () = expHook := exp

  (* ---- declarations of the top level ---- *)

  (* `(a :: k)`, a type variable a declaration's head binds at the kind `k`
     (KindSignatures) *)
  fun kinded ctx : A.binder =
    let
      val s = mark ()
      val () = advance ()
      val v = varid ctx
      val () = expect (T.DCOLON, "after the type variable of a kind signature")
      val k = kind ()
      val () = expect (T.RPAREN, "after a kind signature")
    in
      A.Kinded (ann s, v, k)
    end

  (* the type variables a declaration's head binds after its name, each
     with its kind under KindSignatures *)
  fun headVars ctx =
    let
      fun tvs acc =
        case !cur of
          T.VARID v => let val m = mark () in advance (); tvs (A.Bare (mkName m (q0 v)) :: acc) end
        | T.LPAREN => if on HsLanguage.KindSignatures then tvs (kinded ctx :: acc) else List.rev acc
        | _ => List.rev acc
    in
      tvs []
    end

  (* a type variable of a head, `a`, or `(a :: k)` under KindSignatures *)
  fun headVar ctx =
    case !cur of
      T.VARID _ => A.Bare (varid ctx)
    | T.LPAREN => if on HsLanguage.KindSignatures then kinded ctx else expectedOr ("a type variable", ctx, kindSigned)
    | _ => expected ("a type variable", ctx)

  (* the operator a head of TypeOperators declares: a symbol, or a
     constructor in backquotes *)
  fun headOp ctx =
    let val m = mark ()
    in
      case !cur of
        T.VARSYM s => if isStar s then starType s else (advance (); mkName m (q0 s))
      | T.CONSYM s => (advance (); mkName m (q0 s))
      | T.BACKQUOTE =>
          (advance ();
           case !cur of
             T.CONID c => (advance (); expect (T.BACKQUOTE, "to close a constructor in backquotes"); mkName m (q0 c))
           | _ => expected ("a type constructor", "in backquotes"))
      | _ => expected ("a type operator", ctx)
    end

  fun isHeadOp t =
    case t of
      T.VARSYM _ => true | T.CONSYM _ => true
    | T.BACKQUOTE => (case L.peek 0 of T.CONID _ => true | _ => false)
    | _ => false

  (* the head of a declaration of a type operator (TypeOperators), where
     one starts: `a + b`, `` a `T` b ``, `(a + b) c ...`, `(+) a ...`; its
     name, the variables, and whether more may follow *)
  fun opHead ctx : (A.name * A.binder list * bool) option =
    let
      fun infixHead () = let val l = headVar ctx val c = headOp ctx val r = headVar ctx in (c, [l, r]) end
    in
      if lacking HsLanguage.TypeOperators then NONE
      else
        case !cur of
          T.VARID _ => let val (c, bs) = infixHead () in SOME (c, bs, false) end
        | T.LPAREN =>
            (case (L.peek 0, L.peek 1) of
               (T.VARSYM s, T.RPAREN) =>
                 if isStar s then (advance (); starType s)
                 else let val m = mark () in advance (); advance (); advance (); SOME (mkName m (q0 s), [], true) end
             | (T.CONSYM s, T.RPAREN) => let val m = mark () in advance (); advance (); advance ();
                                                                SOME (mkName m (q0 s), [], true) end
             | (T.VARID _, T.DCOLON) => let val (c, bs) = infixHead () in SOME (c, bs, false) end
             | _ =>
                 let
                   val () = advance ()
                   val (c, bs) = infixHead ()
                 in
                   expect (T.RPAREN, "after the head of a type operator in parentheses"); SOME (c, bs, true)
                 end)
        | _ => NONE
    end

  (* the head of a type operator's declaration, found where a module
     lacking TypeOperators wants a constructor (D11) *)
  fun opHeaded tok =
    if lacking HsLanguage.TypeOperators andalso
       (case (tok, L.peek 0, L.peek 1) of
          (T.VARID _, t, _) => isHeadOp t
        | (T.LPAREN, T.VARSYM _, T.RPAREN) => true
        | (T.LPAREN, T.CONSYM _, T.RPAREN) => true
        | (T.LPAREN, T.VARID _, t) => isHeadOp t
        | _ => false)
    then SOME (HsLanguage.One "TypeOperators")
    else NONE

  (* a declaration's name, a constructor, or with TypeOperators an
     operator's head *)
  fun headName ctx =
    case !cur of
      T.CONID _ => conid ctx
    | t => (case opHeaded t of SOME w => expectedOr ("a constructor", ctx, fn _ => SOME w) | NONE => conid ctx)

  fun simpletype ctx =
    case opHead ctx of
      SOME (c, vs, open_) => (c, if open_ then vs @ headVars ctx else vs)
    | NONE => let val c = headName ctx in (c, headVars ctx) end

  (* a field's `!`, as the Report writes it, whatever the space round it,
     which BangPatterns' lexer makes a BANG where it is a prefix *)
  fun isBang t = case t of T.VARSYM "!" => true | T.BANG => true | _ => false

  (* a field's mark: `!` strict, `~` lazy, or none. `~t` is StrictData's,
     its `~` a prefix occurrence, a space before it and the type right
     after it (GHC's proposal 229), which a module without StrictData
     refuses with its hint, as GHC does *)
  fun fieldMark () : A.strictness =
    case !cur of
      T.TILDE =>
        if not (on HsLanguage.StrictData) then
          (* Strict on and StrictData, which it implies, off after it: the
             message names both (the roadmap's C5) *)
          fail (hinted ("a field marked lazy, `~t`, which only StrictData allows, a field then being strict unless " ^
                        "so marked" ^
                        (if on HsLanguage.Strict then " (Strict is on, and StrictData, which it implies, is off after it)"
                         else ""),
                        HsLanguage.One "StrictData"))
        else if L.currentStart () <= L.lastStop () orelse not (L.nextTight ()) then
          fail "`~` and a space: a field marked lazy is `~t`, a space before `~` and none after it"
        else (advance (); A.Lazy)
    | t => if isBang t then (advance (); A.Strict) else A.Unmarked

  fun startsMark t = case t of T.TILDE => true | _ => isBang t

  fun strictAtype () = let val m = fieldMark () in (m, atype ()) end

  fun isConop t =
    case t of
      T.CONSYM _ => true
    | T.BACKQUOTE => (case L.peek 0 of T.CONID _ => true | _ => false)
    | _ => false

  fun conop () =
    let val m = mark ()
    in
      case !cur of
        T.CONSYM c => (advance (); mkName m (q0 c))
      | T.BACKQUOTE =>
          (advance ();
           case !cur of
             T.CONID c => (advance (); expect (T.BACKQUOTE, "to close a constructor in backquotes"); mkName m (q0 c))
           | _ => expected ("a constructor", "in backquotes"))
      | _ => expected ("a constructor operator", "")
    end

  fun fielddecl () =
    let
      val s = mark ()
      fun more acc =
        case !cur of
          T.COMMA => (advance (); more (var "as a field" :: acc))
        | _ => List.rev acc
      val vs = more [var "as a field"]
      val () = expect (T.DCOLON, "after the fields of a record declaration")
    in
      case fieldMark () of
        A.Unmarked => let val t = polyty () in A.Field (ann s, vs, A.Unmarked, t) end
      | m => let val t = atype () in A.Field (ann s, vs, m, t) end
    end

  (* a side of an infix constructor: ! atype (or ~ atype), or a btype *)
  fun conSide () =
    case fieldMark () of
      A.Unmarked => (A.Unmarked, btype ())
    | m => (m, atype ())

  (* after a constructor declared infix, under TypeOperators: a further
     operator, `Int :+: Bool :+: Char`, which an operand's type would need
     parentheses for, refused there (GHC refuses it too) *)
  fun infixEnd () =
    if on HsLanguage.TypeOperators andalso isTyOp (!cur) then
      fail ("an operator after a constructor declared infix, " ^
            (case !cur of T.BACKQUOTE => "a name in backquotes" | t => T.describe t) ^ ": an operand that is a type " ^
            "operator's application is put in parentheses, `Int :+: (Bool :+: Char)`")
    else ()

  fun isConsymParen () =
    case (!cur, L.peek 0, L.peek 1) of
      (T.LPAREN, T.CONSYM _, T.RPAREN) => true
    | _ => false

  fun args acc =
    if startsAtype (!cur) orelse startsMark (!cur) then args (strictAtype () :: acc) else List.rev acc

  fun recordCon c =
    (* at its { *)
    let
      val () = if on HsLanguage.TraditionalRecordSyntax then () else noRecords "a record declaration"
      val () = advance ()
      val fs =
        case !cur of
          T.RBRACE => (advance (); [])
        | _ => commaList (fielddecl, T.RBRACE, "in a record declaration")
    in
      A.CRec (c, fs)
    end

  (* A constructor of a `data` declaration. Under ExistentialQuantification
     (M25) it may begin `forall tyvar ... .`, the variables it hides, and
     then a context, on them alone, which the checker holds it to: a
     context on the type's own variables is a GADT's local given (the
     roadmap's T4b, D37's (i)). Without the name, a `forall` is refused
     with D11's hint (constrPlain). *)
  fun constr () : A.constr =
    let
      val s = mark ()
      (* contextThen's reading, which is defined after this *)
      fun ctxThen head =
        let
          val st = save ()
          val tried = ((let val t = btype () in case !cur of T.DARROW => SOME t | _ => NONE end) handle HsSource.Error _ => NONE)
        in
          case tried of
            SOME c => (checkContext false c; advance (); (SOME c, head ()))
          | NONE => (restore st; (NONE, head ()))
        end
    in
      if lacking HsLanguage.ExistentialQuantification then constrPlain ()
      else
        case !cur of
          T.VARID "forall" =>
            let
              val vs = forallBinders ()
              val (cx, k) = ctxThen constrPlain
            in
              mkC s (A.CEx (vs, cx, k))
            end
        | _ =>
            (case ctxThen constrPlain of
               (SOME cx, k) => mkC s (A.CEx ([], SOME cx, k))
             | (NONE, k) => k)
    end

  and constrPlain () : A.constr =
    let val s = mark ()
    in
      if startsMark (!cur) then
        let
          val l = conSide ()
          val c = conop ()
          val r = conSide ()
        in
          infixEnd ();
          mkC s (A.CInfix (l, c, r))
        end
      else if isConsymParen () then
        let val c = con "in a constructor declaration"
        in
          case !cur of
            T.LBRACE => mkC s (recordCon c)
          | _ => mkC s (A.CPlain (c, args []))
        end
      else
        let
          val st = save ()
          (* a constructor and its fields, or a btype before a conop: a btype first *)
          val b = btype ()
        in
          if isConop (!cur) then
            let
              val c = conop ()
              val r = conSide ()
            in
              infixEnd ();
              mkC s (A.CInfix ((A.Unmarked, b), c, r))
            end
          else
            (restore st;
             let
               (* an existential's `forall`, which ExistentialQuantification
                  or GADTs allows *)
               val c = case !cur of
                         T.VARID "forall" =>
                           expectedOr ("a constructor", "in a constructor declaration",
                                       fn _ => SOME (HsLanguage.AnyOf ["ExistentialQuantification", "GADTs"]))
                       | _ => conid "in a constructor declaration"
             in
               case !cur of
                 T.LBRACE => mkC s (recordCon c)
               | _ => mkC s (A.CPlain (c, args []))
             end)
        end
    end

  (* ---- GADT syntax for the Report's constructors (GADTSyntax) ---- *)

  (* What a constructor's signature in GADT syntax gives its constructors:
     their fields, each strict or not, or their record's fields. *)
  datatype gadtFields = GadtArgs of (A.strictness * A.ty) list | GadtRecord of A.field list

  (* the names of the constructors of GADT syntax with two fields that are
     operators: infix where the module declares their fixity, as GHC has
     them (`infixGadt`) *)
  val gadtOps : string list ref = ref []

  fun startsGadtSig t = case t of T.CONID _ => true | T.LPAREN => true | _ => false

  (* `C1, ..., Cn :: t1 -> ... -> tk -> T a1 ... am`, or `:: {fields} ->
     T a1 ... am`: its constructors, their fields and its result *)
  fun gadtSig () =
    let
      fun more acc =
        case !cur of
          T.COMMA => (advance (); more (con "in a constructor's signature" :: acc))
        | _ => List.rev acc
      val cs = more [con "in a constructor's signature"]
      val () = expect (T.DCOLON, "after the constructors of a signature in GADT syntax")
      val () =
        case !cur of
          T.VARID "forall" =>
            fail "a `forall` in a constructor's signature in GADT syntax, which rhc reads for the Report's constructors alone"
        | _ => ()
      val st = save ()
      val context = ((ignore (btype ()); !cur = T.DARROW) handle HsSource.Error _ => false)
      val () =
        if context then
          fail ("a context in a constructor's signature in GADT syntax, which rhc reads for the Report's " ^
                "constructors alone")
        else restore st
    in
      case !cur of
        T.LBRACE =>
          let
            val () = if on HsLanguage.TraditionalRecordSyntax then () else noRecords "a record declaration"
            val () = advance ()
            val fs =
              case !cur of
                T.RBRACE => (advance (); [])
              | _ => commaList (fielddecl, T.RBRACE, "in a record declaration")
            val () = expect (T.RARROW, "after the fields of a constructor's signature in GADT syntax")
          in
            (cs, GadtRecord fs, btype ())
          end
      | _ =>
          let
            fun args acc =
              let val a = case fieldMark () of A.Unmarked => (A.Unmarked, optype ()) | m => (m, atype ())
              in
                case (!cur, a) of
                  (T.RARROW, _) => (advance (); args (a :: acc))
                | (_, (A.Unmarked, r)) => (cs, GadtArgs (List.rev acc), r)
                | (_, (_, A.T (ta, _))) => failAt (ta, "a strict result of a constructor's signature in GADT syntax")
              end
          in
            args []
          end
    end

  (* The Report's constructors of a signature in GADT syntax of the type
     `c` of the parameters `vs`: its result is `c` applied to as many
     distinct type variables, each the parameter in its place, and its
     fields name no other (no existential constructor). *)
  fun gadtConstrs (A.Name (_, {name = tycon, ...}), vs) (cs, fields, r as A.T (ra, _)) : A.constr list =
    let
      fun spine (t as A.T (_, x), acc) =
        case x of
          A.TParen t => spine (t, acc)
        | A.TSeq _ => spine (opView t, acc)
        | A.TSig (t, _) => spine (t, acc)
        | A.TApp (f, a) => spine (f, a :: acc)
        | A.TCon (A.Name (_, {qual = "", name})) => if name = tycon then SOME acc else NONE
        | _ => NONE
      fun var (A.T (_, x)) =
        case x of
          A.TVar (A.Name (_, {name, ...})) => SOME name
        | A.TParen t => var t
        | A.TSig (t, _) => var t
        | _ => NONE
      fun notOurs () =
        failAt (ra, "a constructor's signature in GADT syntax whose result is `" ^ tycon ^ "` of other than a " ^
                    "distinct type variable for each of its parameters: a GADT's, which rhc does not have")
      val args =
        case spine (r, []) of
          SOME args => args
        | NONE => failAt (ra, "a constructor's signature in GADT syntax whose result is not the type `" ^ tycon ^
                              "` it declares")
      val names = List.map (fn a => case var a of SOME n => n | NONE => notOurs ()) args
      fun distinct [] = true
        | distinct (n :: ns) = not (List.exists (fn m => m = n) ns) andalso distinct ns
      val () = if length names = length vs andalso distinct names then () else notOurs ()
      val sigma = ListPair.zip (names, List.map A.binderName vs)
      fun conName (A.Name (_, {name, ...})) = name
      fun go c (A.T (a, x)) =
        A.T (a,
          case x of
            A.TVar (A.Name (na, {name, ...})) =>
              (case List.find (fn (n, _) => n = name) sigma of
                 SOME (_, A.Name (_, q)) => A.TVar (A.Name (na, q))
               | NONE =>
                   failAt (a, "the type variable `" ^ name ^ "` in the fields of `" ^ conName c ^ "` and not in its " ^
                              "result: an existential constructor, which rhc does not read in GADT syntax"))
          | A.TCon _ => x
          | A.TApp (f, b) => A.TApp (go c f, go c b)
          | A.TFun (f, b) => A.TFun (go c f, go c b)
          | A.TList t => A.TList (go c t)
          | A.TTuple ts => A.TTuple (List.map (go c) ts)
          | A.TParen t => A.TParen (go c t)
          | A.TSig (t, k) => A.TSig (go c t, k)
          | A.TForall _ => failAt (a, "a `forall` in the signature of `" ^ conName c ^ "`, which rhc does not read in " ^
                                      "GADT syntax")
          (* TypeOperators: the operands, and a type variable that is an
             operator, as a variable *)
          | A.TSeq items =>
              A.TSeq (List.map (fn A.TA t => A.TA (go c t)
                                 | A.TO (A.VarOp (A.Name (na, {name, ...}))) =>
                                     (case List.find (fn (n, _) => n = name) sigma of
                                        SOME (_, A.Name (_, q)) => A.TO (A.VarOp (A.Name (na, q)))
                                      | NONE =>
                                          failAt (na, "the type variable `" ^ name ^ "` in the fields of `" ^ conName c ^
                                                      "` and not in its result: an existential constructor, which " ^
                                                      "rhc does not read in GADT syntax"))
                                 | item => item)
                                items))
      (* a field of the Report's constructor is an atype: an application,
         a btype in the signature, or an operator's (TypeOperators) goes in
         parentheses (written nowhere) *)
      fun atype (t as A.T ({span, ...}, A.TApp _)) = A.T ({span = span, toks = []}, A.TParen t)
        | atype (t as A.T ({span, ...}, A.TSeq _)) = A.T ({span = span, toks = []}, A.TParen t)
        | atype t = t
      fun one (c as A.Name (ca, {name, ...})) =
        case fields of
          GadtArgs fs =>
            (if length fs = 2 andalso String.isPrefix ":" name then gadtOps := name :: !gadtOps else ();
             A.C (ca, A.CPlain (c, List.map (fn (s, t) => (s, atype (go c t))) fs)))
        | GadtRecord fs => A.C (ca, A.CRec (c, List.map (fn A.Field (fa, ns, s, t) => A.Field (fa, ns, s, go c t)) fs))
    in
      List.map one cs
    end

  (* the constructors of `data` or `newtype` in GADT syntax, at its
     `where` *)
  fun gadtDecl (c, vs) =
    (advance ();
     List.concat
       (List.map (gadtConstrs (c, vs))
          (block ("a constructor's signature", "the constructors of a declaration in GADT syntax", startsGadtSig,
                  gadtSig))))

  (* A constructor of two fields of GADT syntax that is an operator, its
     fixity declared, made infix, as GHC makes it. *)
  fun infixGadt (ds : A.decl list) =
    case !gadtOps of
      [] => ds
    | ops =>
        let
          fun opName (A.VarOp (A.Name (_, {name, ...}))) = name
            | opName (A.ConOp (A.Name (_, {name, ...}))) = name
          val fixed = List.concat (List.map (fn A.D (_, A.DFixity (_, _, qs)) => List.map opName qs | _ => []) ds)
          fun has (xs, n) = List.exists (fn x => x = n) xs
          fun infixed (k as A.C (ka, x)) =
            case x of
              A.CPlain (n as A.Name (_, {name, ...}), [l, r]) =>
                if has (ops, name) andalso has (fixed, name) then A.C (ka, A.CInfix (l, n, r)) else k
            | _ => k
        in
          List.map (fn A.D (a, A.DData (cx, c, vs, ks, dv)) => A.D (a, A.DData (cx, c, vs, List.map infixed ks, dv))
                     | d => d)
                   ds
        end

  fun qtycls ctx =
    let val m = mark ()
    in
      case !cur of
        T.CONID c => (advance (); mkName m (q0 c))
      | T.QCONID (q, c) => (advance (); mkName m {qual = q, name = c})
      | _ => expected ("a class", ctx)
    end

  (* a deriving strategy after `deriving` (DerivingStrategies): `stock`,
     `anyclass` or `newtype`; `stock` and `anyclass` stay variables
     elsewhere. Without DerivingStrategies none is read, and the clause
     fails as 98's does *)
  fun strategy () =
    let fun named st = (advance (); SOME st)
    in
      if not (on HsLanguage.DerivingStrategies) then NONE
      else
        case !cur of
          T.NEWTYPE => named A.Newtype
        | T.VARID "stock" => named A.Stock
        | T.VARID "anyclass" => named A.Anyclass
        | _ => NONE
    end

  (* a class of a `deriving` clause in parentheses, with the types it is
     given before the data type (MultiParamTypeClasses, `deriving (C u)`);
     without the extension 98's refusal of a type there stands, and 2010's
     hints it *)
  fun derivClass () =
    let
      val c = qtycls "in a `deriving` clause"
      fun more acc =
        if not (startsAtype (!cur)) then List.rev acc
        else if on HsLanguage.MultiParamTypeClasses then more (atype () :: acc)
        else if HsLanguage.edition (!language) = HsLanguage.Haskell2010 then
          fail (hinted ("a class given types in a `deriving` clause, which MultiParamTypeClasses allows",
                        HsLanguage.One "MultiParamTypeClasses"))
        else List.rev acc
    in
      (c, more [])
    end

  (* the deriving clauses of a data type: one, or with DerivingStrategies
     several, each with its strategy *)
  fun deriving () =
    case !cur of
      T.DERIVING =>
        let
          val m = mark ()
          val () = advance ()
          val st = strategy ()
          val d =
            case !cur of
              T.LPAREN =>
                (advance ();
                 case !cur of
                   T.RPAREN => (advance (); A.Deriv (ann m, st, true, []))
                 | _ =>
                     let val cs = commaList (derivClass, T.RPAREN, "in a `deriving` clause")
                     in A.Deriv (ann m, st, true, cs) end)
            (* a strategy, which DerivingStrategies allows *)
            | T.VARID w =>
                if (w = "stock" orelse w = "anyclass") andalso lacking HsLanguage.DerivingStrategies then
                  expectedOr ("a class", "after `deriving`", fn _ => SOME (HsLanguage.One "DerivingStrategies"))
                else let val c = qtycls "after `deriving`" in A.Deriv (ann m, st, false, [(c, [])]) end
            | T.NEWTYPE =>
                expectedOr ("a class", "after `deriving`",
                            fn _ => if lacking HsLanguage.DerivingStrategies then SOME (HsLanguage.One "DerivingStrategies")
                                    else NONE)
            | _ => let val c = qtycls "after `deriving`" in A.Deriv (ann m, st, false, [(c, [])]) end
          (* DerivingVia: `via t` after the classes, the clause's strategy;
             without it `via` is left, and the declaration ends there *)
          val d =
            case (!cur, d) of
              (T.VARID "via", A.Deriv (a, NONE, paren, cs)) =>
                if on HsLanguage.DerivingVia then (advance (); A.Deriv (a, SOME (A.Via (btype ())), paren, cs)) else d
            | (T.VARID "via", A.Deriv (a, SOME _, _, _)) =>
                if on HsLanguage.DerivingVia
                then failAt (a, "a `deriving` clause with a strategy before its classes and `via` after them")
                else d
            | _ => d
          (* a second clause with DerivingStrategies; without, the
             declaration ends, as 98's does *)
          val rest = case !cur of
                       T.DERIVING => if on HsLanguage.DerivingStrategies then deriving () else []
                     | _ => []
        in
          d :: rest
        end
    | _ => []

  (* [context =>] and what `head` reads, by reading a type and looking at
     the token after it *)
  fun contextThen (simple : bool) (head : unit -> 'a) : A.ty option * 'a =
    let
      val st = save ()
      val tried =
        ((let val t = btype ()
          in
            case !cur of
              T.DARROW => SOME t
            | _ => NONE
          end)
         handle HsSource.Error _ => NONE)
    in
      case tried of
        SOME c => (checkContext simple c; advance (); (SOME c, head ()))
      | NONE => (restore st; (NONE, head ()))
    end

  fun checkCdecl (d as A.D (a, x)) =
    case x of
      A.DPat (A.P (_, A.PVar _), _) => d
    | A.DPat _ => failAt (a, "a pattern binding in a class declaration")
    | _ => d

  fun checkIdecl (d as A.D (a, x)) =
    case x of
      A.DFun _ => d
    | A.DPat (A.P (_, A.PVar _), _) => d
    | A.DPat _ => failAt (a, "a pattern binding in an instance declaration")
    | A.DSig _ =>
        if on HsLanguage.InstanceSigs then d
        else failAt (a, hinted ("a type signature in an instance declaration" ^ allows "InstanceSigs",
                                HsLanguage.One "InstanceSigs"))
    | A.DFixity _ => failAt (a, "a fixity declaration in an instance declaration")
    | _ => d

  (* Is the type a legal `inst`? *)
  fun checkInst (A.T (ia, x)) =
    let
      (* a refusal of an instance head of another form, which
         FlexibleInstances allows, with D11's hint *)
      fun flexible (at, msg) = failAt (at, hinted (msg ^ allows "FlexibleInstances", HsLanguage.One "FlexibleInstances"))
      fun tv (A.T (_, A.TVar (A.Name (_, {name, ...})))) = name
        | tv (A.T (_, A.TSig (t, _))) = tv t
        | tv (A.T (a, _)) = flexible (a, "an instance head whose arguments are not type variables")
      fun distinct vs =
        case vs of
          [] => ()
        | v :: rest =>
            if List.exists (fn w => w = v) rest then flexible (ia, "the type variable `" ^ v ^ "` twice in an instance head")
            else distinct rest
      fun spine (A.T (_, A.TApp (h, a)), acc) = spine (h, tv a :: acc)
        | spine (A.T (_, A.TCon _), acc) = acc
        | spine (A.T (_, A.TSig (h, _)), acc) = spine (h, acc)
        | spine (A.T (a, _), _) = flexible (a, "an instance head that is not a type constructor applied to type variables")
    in
      case x of
        A.TCon _ => ()
      (* KindSignatures' `(t :: k)`: `t` as in parentheses *)
      | A.TSig (t as A.T (_, y), _) =>
          (case y of
             A.TApp _ => distinct (spine (t, []))
           | A.TFun (a, b) => distinct [tv a, tv b]
           | _ => checkInst t)
      | A.TList t => ignore (tv t)
      | A.TParen (A.T (_, A.TFun (a, b))) => distinct [tv a, tv b]
      | A.TParen (h as A.T (_, A.TApp _)) => distinct (spine (h, []))
      | A.TParen (A.T (_, A.TCon _)) => ()
      | A.TParen (q as A.T (_, A.TSeq _)) => checkInst (A.T (ia, A.TParen (opView q)))
      | A.TTuple ts => distinct (List.map tv ts)
      | _ => flexible (ia, "an instance head that is not a type constructor applied to type variables")
    end

  (* GHC's pragma of overlap after `instance`, which a module of Haskell
     98 reads as a comment (the roadmap's D6) *)
  fun overlapPragma () =
    if HsLanguage.edition (!language) = HsLanguage.Haskell98 then NONE
    else
      List.foldl (fn ({kind, ...} : T.trivium, acc) =>
                    case kind of
                      T.OverlappingPragma => SOME A.Overlapping
                    | T.OverlappablePragma => SOME A.Overlappable
                    | T.OverlapsPragma => SOME A.Overlaps
                    | T.IncoherentPragma => SOME A.Incoherent
                    | _ => acc)
        NONE (L.trivia ())

  (* A strict binding, `!p = e` (BangPatterns), forced before the body of
     its `let` or `where`: the top level, a class and an instance have no
     body to force it before, and refuse one, as GHC does ("Top-level
     strict bindings aren't allowed"). Its `!` may be in parentheses. *)
  fun banged (A.P (_, x)) = case x of A.PBang _ => true | A.PParen p => banged p | _ => false

  fun unforced (d as A.D (a, A.DPat (p, _))) =
        if banged p then
          failAt (a, "a strict binding at the top level, in a class or in an instance, which has no body to force it " ^
                     "before: a `!` binds strictly in `let` and `where` alone")
        else d
    | unforced d = d

  val lazyNewtype = "a `newtype` whose field is marked lazy, `~t`: a newtype's field takes no mark"

  fun classBody what =
    case !cur of
      T.WHERE => (advance (); SOME (block ("a declaration", what, startsDecl, unforced o decl)))
    | _ => NONE

  (* a declaration of a class's body: decl's, and with DefaultSignatures
     `default v :: [forall tyvar ... .] [context =>] t`, the default
     method's own signature, its `forall` as a signature's; without it
     `default` ends the body, as 98's does, and the module's end is wanted
     there, with the hint *)
  fun cdecl () =
    case !cur of
      T.DEFAULT =>
        let
          val s = mark ()
          val () = advance ()
          val v = var "after `default` in a class"
          val () = expect (T.DCOLON, "after the variable of a default signature")
          val (c, t) = sigtype ()
        in
          mkD s (A.DDefaultSig ([v], c, t))
        end
    | _ => unforced (decl ())

  fun classDeclBody what =
    case !cur of
      T.WHERE =>
        (advance ();
         SOME (block ("a declaration", what, fn t => startsDecl t orelse (t = T.DEFAULT andalso on HsLanguage.DefaultSignatures),
                      cdecl)))
    | _ => NONE

  (* a context of `data` or `newtype`, refused where DatatypeContexts is
     off (NoDatatypeContexts) *)
  fun datatypeContext cx =
    case cx of
      SOME (A.T (a, _)) =>
        if on HsLanguage.DatatypeContexts then ()
        else failAt (a, hinted ("a context on a data type, with DatatypeContexts turned off",
                                HsLanguage.One "DatatypeContexts"))
    | NONE => ()

  (* `type T :: k`, or `type T1, T2 :: k`, at what follows `type`: a type's
     name, a constructor or an operator in parentheses, then `::` or `,` *)
  fun kindSigAhead () =
    case (!cur, L.peek 0, L.peek 1, L.peek 2) of
      (T.CONID _, T.DCOLON, _, _) => true
    | (T.CONID _, T.COMMA, _, _) => true
    | (T.LPAREN, T.VARSYM _, T.RPAREN, t) => t = T.DCOLON orelse t = T.COMMA
    | (T.LPAREN, T.CONSYM _, T.RPAREN, t) => t = T.DCOLON orelse t = T.COMMA
    | _ => false

  (* a standalone kind signature (StandaloneKindSignatures), after `type`:
     its type, a constructor or an operator in parentheses, and the kind;
     several types, `T1, T2 :: k`, refused, as GHC refuses them *)
  fun kindSig s =
    let
      fun one () =
        case !cur of
          T.CONID _ => conid "in a kind signature"
        | T.LPAREN =>
            let val m = mark ()
            in
              advance ();
              case !cur of
                T.VARSYM o_ => (advance (); expect (T.RPAREN, "after an operator in parentheses"); mkName m (q0 o_))
              | T.CONSYM o_ => (advance (); expect (T.RPAREN, "after an operator in parentheses"); mkName m (q0 o_))
              | _ => expected ("an operator in parentheses", "in a kind signature")
            end
        | _ => expected ("a type's name", "in a kind signature")
      val cs = [one ()]
      val () =
        case !cur of
          T.COMMA => fail "several types in one kind signature, `T1, T2 :: k`: a kind signature names one type, as GHC's does"
        | _ => ()
      val () = expect (T.DCOLON, "in a kind signature")
      val k = kind ()
    in
      mkD s (A.DKindSig (cs, k))
    end

  fun topdecl () : A.decl =
    let val s = mark ()
    in
      case !cur of
        T.TYPE =>
          (advance ();
           if on HsLanguage.StandaloneKindSignatures andalso kindSigAhead () then kindSig s
           else
           let
             val (c, vs) = simpletype "in a type synonym declaration"
             (* a type's kind, `type T :: k`, which StandaloneKindSignatures allows *)
             fun wants T.DCOLON = if null vs then SOME (HsLanguage.One "StandaloneKindSignatures") else NONE
               | wants t = kindSigned t
             val () = expectOr (T.EQUALS, "in a type synonym declaration", wants)
             (* a polymorphic type through a synonym, which LiberalTypeSynonyms
                allows with RankNTypes (the roadmap's M26) *)
             val () =
               case !cur of
                 T.VARID "forall" =>
                   if on HsLanguage.ExplicitForAll andalso not (on HsLanguage.RankNTypes) then
                     fail (hinted ("`forall` heading the type of a synonym, a polymorphic type through a synonym",
                                   HsLanguage.One "RankNTypes"))
                   else ()
               | _ => ()
             val t = polyty ()
           in
             mkD s (A.DType (c, vs, t))
           end)
      | T.DATA =>
          (advance ();
           let
             val (cx, (c, vs)) = contextThen false (fn () => simpletype "in a `data` declaration")
             val () = datatypeContext cx
             fun more acc =
               case !cur of
                 T.BAR => (advance (); more (constr () :: acc))
               | _ => List.rev acc
             (* a declaration with no constructors, which EmptyDataDecls
                allows (2010's 4.2.1), and GADT syntax's `where`, which
                GADTSyntax allows *)
             fun ends t = t = T.SEMI orelse t = T.VSEMI orelse t = T.RBRACE orelse t = T.VRBRACE orelse t = T.EOF
                          orelse t = T.DERIVING
             fun wants T.WHERE = SOME (HsLanguage.One "GADTSyntax")
               | wants t = if ends t andalso lacking HsLanguage.EmptyDataDecls then SOME (HsLanguage.One "EmptyDataDecls")
                           else kindSigned t
             val cs =
               if !cur = T.WHERE andalso on HsLanguage.GADTSyntax then
                 case gadtDecl (c, vs) of
                   [] => failFrom (s, "a `data` declaration in GADT syntax with no constructors")
                 | cs => cs
               (* EmptyDataDecls (Haskell 2010's 4.2.1, `data [context =>]
                  simpletype [= constrs] [deriving]`): a type with no
                  constructors where the declaration ends or `deriving`
                  follows *)
               else if on HsLanguage.EmptyDataDecls andalso ends (!cur) then []
               else (expectOr (T.EQUALS, "in a `data` declaration", wants); more [constr ()])
             val d = deriving ()
           in
             mkD s (A.DData (cx, c, vs, cs, d))
           end)
      | T.NEWTYPE =>
          (advance ();
           let
             val (cx, (c, vs)) = contextThen false (fn () => simpletype "in a `newtype` declaration")
             val () = datatypeContext cx
             val k =
               if !cur = T.WHERE andalso on HsLanguage.GADTSyntax then
                 case gadtDecl (c, vs) of
                   [k] => k
                 | _ => failFrom (s, "a `newtype` in GADT syntax with other than one constructor")
               else (expectOr (T.EQUALS, "in a `newtype` declaration",
                               fn T.WHERE => SOME (HsLanguage.One "GADTSyntax") | t => kindSigned t);
                     constr ())
             val () =
               case k of
                 A.C (_, A.CPlain (_, [(A.Unmarked, _)])) => ()
               | A.C (_, A.CRec (_, [A.Field (_, [_], A.Unmarked, _)])) => ()
               | A.C (a, A.CPlain (_, [(A.Lazy, _)])) => failAt (a, lazyNewtype)
               | A.C (a, A.CRec (_, [A.Field (_, [_], A.Lazy, _)])) => failAt (a, lazyNewtype)
               | A.C (a, A.CEx _) => failAt (a, "a `newtype` whose constructor hides types (`forall` or a context), " ^
                                                "which a newtype's constructor cannot (ExistentialQuantification)")
               | A.C (a, _) => failAt (a, "a `newtype` whose constructor has other than one field, or a strict one")
             val d = deriving ()
           in
             mkD s (A.DNewtype (cx, c, vs, k, d))
           end)
      | T.CLASS =>
          (advance ();
           let
             val (cx, (c, params)) =
               contextThen true (fn () =>
                 let
                   (* TypeOperators: a class that is an operator, `a :=: b`,
                      its parameters two or more *)
                   val opClass = opHead "in a class declaration"
                   val c = case opClass of SOME (c, _, _) => c | NONE => headName "in a class declaration"
                   (* KindSignatures: a variable of the head `(a :: k)` *)
                   fun binder ctx = if !cur = T.LPAREN then kinded ctx else A.Bare (varid ctx)
                   fun first () =
                     if !cur = T.LPAREN andalso on HsLanguage.KindSignatures then kinded "after the name of a class"
                     else if !cur = T.LPAREN then expectedOr ("a variable", "after the name of a class", kindSigned)
                     else A.Bare (varid "after the name of a class")
                   (* MultiParamTypeClasses: the class's further variables;
                      without it, a module of Haskell 2010 told so (one of 98
                      reads to the end of its module as before, its refusal
                      hinted there) *)
                   val multi = HsLanguage.One "MultiParamTypeClasses"
                   fun more acc =
                     case !cur of
                       T.VARID _ => further acc
                     | T.LPAREN => if on HsLanguage.KindSignatures then further acc else List.rev acc
                     | _ => List.rev acc
                   and further acc =
                     if on HsLanguage.MultiParamTypeClasses then more (binder "" :: acc)
                     else if HsLanguage.edition (!language) = HsLanguage.Haskell2010 then
                       fail (hinted ("a class of several parameters, which MultiParamTypeClasses allows", multi))
                     else (leave multi; List.rev acc)
                   val vs =
                     case opClass of
                       NONE => more [first ()]
                     | SOME (A.Name (ca, _), vs0, open_) =>
                         let
                           val vs = if not open_ then vs0 else if null vs0 then more [first ()] else more (List.rev vs0)
                         in
                           if length vs = 1 orelse on HsLanguage.MultiParamTypeClasses then ()
                           else failAt (ca, hinted ("a class of several parameters, which MultiParamTypeClasses allows",
                                                    multi));
                           vs
                         end
                   (* FunctionalDependencies: `| a b -> c, c -> a`, each
                      side's variables any number, as GHC reads them;
                      without it, a module of Haskell 2010 told so *)
                   fun side acc = case !cur of T.VARID _ => side (varid "" :: acc) | _ => List.rev acc
                   fun fundep () =
                     let
                       val l = side []
                       val () = expect (T.RARROW, "in a functional dependency")
                     in
                       A.FunDep (l, side [])
                     end
                   fun fundeps acc = case !cur of T.COMMA => (advance (); fundeps (fundep () :: acc)) | _ => List.rev acc
                   val fds =
                     case !cur of
                       T.BAR =>
                         if on HsLanguage.FunctionalDependencies then (advance (); fundeps [fundep ()])
                         else if HsLanguage.edition (!language) = HsLanguage.Haskell2010 then
                           fail (hinted ("a class's functional dependencies, which FunctionalDependencies allows",
                                         HsLanguage.One "FunctionalDependencies"))
                         else (leave (HsLanguage.One "FunctionalDependencies"); [])
                     | _ => []
                 in (c, (vs, fds)) end)
             val body = Option.map (List.map checkCdecl) (classDeclBody "the body of a class")
           in
             mkD s (A.DClass (cx, c, params, body))
           end)
      | T.DERIVING =>
          if not (on HsLanguage.StandaloneDeriving) then decl ()
          else
          (* StandaloneDeriving: `deriving [strategy] instance [cx =>] C t`,
             and with DerivingVia `deriving via t instance ...`; `C u t`
             under MultiParamTypeClasses, the type the last *)
          let
            val () = advance ()
            val st = case !cur of
                       T.VARID "via" => if on HsLanguage.DerivingVia then (advance (); SOME (A.Via (btype ()))) else strategy ()
                     | _ => strategy ()
            val () = expect (T.INSTANCE, "in a `deriving` declaration")
            val (cx, (c, us, t)) =
              contextThen true (fn () =>
                let
                  val c = qtycls "in a `deriving` declaration"
                  fun more acc =
                    if not (startsAtype (!cur)) then List.rev acc
                    else if on HsLanguage.MultiParamTypeClasses then more (atype () :: acc)
                    else if HsLanguage.edition (!language) = HsLanguage.Haskell2010 then
                      fail (hinted ("a deriving declaration at several types, which MultiParamTypeClasses allows",
                                    HsLanguage.One "MultiParamTypeClasses"))
                    else List.rev acc
                  val ts = more [atype ()]
                  val t = List.last ts
                in
                  checkInst t; (c, List.take (ts, length ts - 1), t)
                end)
          in
            mkD s (A.DDeriving (st, cx, c, us, t))
          end
      | T.INSTANCE =>
          (advance ();
           let
             val overlap = overlapPragma ()
             (* TypeOperators: a head of a class operator, `t1 :=: t2` or
                `(:=:) t1 t2`, read as a type, then as a class and its
                types *)
             fun opHeadInst () =
               let
                 val m = mark ()
                 val t = optype ()
                 fun spine (A.T (_, A.TApp (f, a)), acc) = spine (f, a :: acc)
                   | spine (A.T (_, A.TCon c), acc) = (c, acc)
                   | spine (A.T (a, _), _) = failAt (a, "an instance head that is not a class applied to types")
                 val (c, ts) = spine (opView t, [])
                 val () =
                   case ts of
                     [] => failFrom (m, "an instance head with no type")
                   | [_] => ()
                   | _ => if on HsLanguage.MultiParamTypeClasses then ()
                          else failFrom (m, hinted ("an instance at several types, which MultiParamTypeClasses allows",
                                                    HsLanguage.One "MultiParamTypeClasses"))
               in
                 (* an operator's operand, an application unparenthesised,
                    checked as the parenthesised argument of a head *)
                 if on HsLanguage.FlexibleInstances then ()
                 else List.app (fn t as A.T (a, A.TApp _) => checkInst (A.T (a, A.TParen t)) | t => checkInst t) ts;
                 (c, ts)
               end
             val (cx, (c, ts)) =
               contextThen true (fn () =>
                 if on HsLanguage.TypeOperators then opHeadInst () else
                 let
                   val c = qtycls "in an instance declaration"
                   val t = atype ()
                   (* MultiParamTypeClasses: the head's further types *)
                   fun more acc =
                     if not (startsAtype (!cur)) then List.rev acc
                     else if on HsLanguage.MultiParamTypeClasses then more (atype () :: acc)
                     else if HsLanguage.edition (!language) = HsLanguage.Haskell2010 then
                       fail (hinted ("an instance at several types, which MultiParamTypeClasses allows",
                                     HsLanguage.One "MultiParamTypeClasses"))
                     else (leave (HsLanguage.One "MultiParamTypeClasses"); List.rev acc)
                   val ts = more [t]
                 in
                   (* FlexibleInstances: a head of any types *)
                   if on HsLanguage.FlexibleInstances then () else List.app checkInst ts;
                   (c, ts)
                 end)
             val body = Option.map (List.map checkIdecl) (classBody "the body of an instance")
           in
             mkD s (A.DInstance (overlap, cx, c, ts, body))
           end)
      | T.DEFAULT =>
          (advance ();
           expect (T.LPAREN, "after `default`");
           case !cur of
             T.RPAREN => (advance (); mkD s (A.DDefault []))
           | _ => mkD s (A.DDefault (commaList (ty, T.RPAREN, "in a default declaration"))))
      | T.FOREIGN =>
          (* Haskell 2010's 8.4: `foreign import callconv [safety] impent var
             :: ftype` and `foreign export callconv expent var :: ftype`, an
             entity a string; `safe` and `unsafe` are a safety where a
             variable follows, and the variable where `::` does *)
          (advance ();
           let
             val export =
               case !cur of
                 T.IMPORT => (advance (); false)
               | T.VARID "export" => (advance (); true)
               | _ => expected ("`import` or `export`", "after `foreign`")
             val cc = varid "for the calling convention of a foreign declaration"
             val safety =
               case (export, !cur, L.peek 0) of
                 (false, T.VARID "safe", t) => if t = T.DCOLON then NONE else SOME (varid "")
               | (false, T.VARID "unsafe", t) => if t = T.DCOLON then NONE else SOME (varid "")
               | _ => NONE
             val entity = case !cur of T.STRING _ => SOME (literal "") | _ => NONE
             val v = var "in a foreign declaration"
             val () = expect (T.DCOLON, "in a foreign declaration")
             val t = ty ()
           in
             mkD s (A.DForeign {export = export, callconv = cc, safety = safety, entity = entity, var = v, ty = t})
           end)
      | _ => unforced (decl ())
    end

  (* ---- modules ---- *)

  fun subList (name : unit -> A.name) =
    (* at its ( *)
    let val () = advance ()
    in
      case !cur of
        T.DOTDOT => (advance (); expect (T.RPAREN, "after `(..`"); A.SubAll)
      | T.RPAREN => (advance (); A.SubList [])
      | _ => A.SubList (commaList (name, T.RPAREN, "in the list of an entity"))
    end

  fun cname () =
    case !cur of
      T.VARID _ => var ""
    | T.CONID _ => con ""
    | T.LPAREN => (case L.peek 0 of T.CONSYM _ => con "" | _ => var "")
    | _ => expected ("a name", "in the list of an entity")

  (* a type operator in parentheses as a list names it, at its `(`
     (TypeOperators): a constructor's symbol, alone or with its list, a
     qualified one in an export list; a variable's symbol there is a
     value's, with a list or not (GHC's reading) *)
  fun opEntityAhead inExport =
    case (!cur, L.peek 0, L.peek 1, L.peek 2) of
      (T.LPAREN, T.CONSYM _, T.RPAREN, _) => true
    | (T.LPAREN, T.QCONSYM _, T.RPAREN, _) => inExport
    | _ => false

  fun entity (inExport : bool) : A.entity =
    let
      val s = mark ()
      val list = if inExport then "an export list" else "an import list"
      (* a variable, or a built-in name refused *)
      fun plain () =
        let
          val builtin =
            case (!cur, L.peek 0) of
              (T.LBRACKET, T.RBRACKET) => SOME "[]"
            | (T.LPAREN, T.RPAREN) => SOME "()"
            | (T.LPAREN, T.COMMA) => SOME "(,)"
            | (T.LPAREN, T.RARROW) => SOME "->"
            | _ => NONE
        in
          case builtin of
            SOME b =>
              fail ("`" ^ b ^ "` in " ^ (if inExport then "an export" else "an import") ^
                    " list: built-in syntax, which is always in scope and no list names (5.6.2)")
          | NONE =>
              if inExport then mkEnt s (A.EntVar (qvar "in an export list"))
              else mkEnt s (A.EntVar (var "in an import list"))
        end
    in
      case !cur of
        (* ExplicitNamespaces' `type`, which TypeOperators implies and rhc
           does not support: refused where written, naming both (C4) *)
        T.TYPE =>
          if on HsLanguage.TypeOperators then
            fail (hinted ("the keyword `type` in " ^ list ^ ", a namespace that ExplicitNamespaces gives, which " ^
                          "TypeOperators implies", HsLanguage.One "ExplicitNamespaces"))
          else expectedOr ("a variable", "in " ^ list, fn _ => SOME (HsLanguage.One "ExplicitNamespaces"))
      | T.LPAREN =>
          if not (opEntityAhead inExport) then
            (* `(+)(..)`: an operator of a variable's symbol names a value
               in a list, and only ExplicitNamespaces' `type` a type's, as
               GHC has it *)
            case (on HsLanguage.TypeOperators, L.peek 0, L.peek 1, L.peek 2) of
              (true, T.VARSYM o_, T.RPAREN, T.LPAREN) =>
                fail (hinted ("`(" ^ o_ ^ ")` with a list of items in " ^ list ^ ": an operator of a variable's symbol " ^
                              "there is a value, and a type operator of one is named after the keyword `type`, which " ^
                              "ExplicitNamespaces gives", HsLanguage.One "ExplicitNamespaces"))
            | _ => plain ()
          else if on HsLanguage.TypeOperators then
            let
              val () = advance ()
              val q = case !cur of
                        T.CONSYM o_ => q0 o_
                      | T.QCONSYM (m, o_) => {qual = m, name = o_}
                      | _ => expected ("an operator", "in parentheses")
              val () = (advance (); advance ())
              val n = mkName s q
            in
              case !cur of
                T.LPAREN => mkEnt s (A.EntType (n, SOME (subList cname)))
              | _ => mkEnt s (A.EntType (n, NONE))
            end
          (* a constructor's symbol alone without TypeOperators: 98's
             refusal, with D11's hint *)
          else (plain () handle HsSource.Error (sp, msg) =>
                                  raise HsSource.Error (sp, hinted (msg, HsLanguage.One "TypeOperators")))
      | T.MODULE =>
          if inExport then (advance (); mkEnt s (A.EntModule (modid "after `module` in an export list")))
          else fail "`module` in an import list: only an export list names a module"
      | T.CONID c =>
          (advance ();
           let val n = mkName s (q0 c)
           in
             case !cur of
               T.LPAREN => mkEnt s (A.EntType (n, SOME (subList cname)))
             | _ => mkEnt s (A.EntType (n, NONE))
           end)
      | T.QCONID (q, c) =>
          if inExport then
            (advance ();
             let val n = mkName s {qual = q, name = c}
             in
               case !cur of
                 T.LPAREN => mkEnt s (A.EntType (n, SOME (subList cname)))
               | _ => mkEnt s (A.EntType (n, NONE))
             end)
          else fail "a qualified name in an import list"
      | _ => plain ()
    end

  fun entityList (inExport : bool) : A.entity list =
    (* at its ( *)
    let
      val ctx = if inExport then "in an export list" else "in an import list"
      val () = advance ()
      fun more acc =
        case !cur of
          T.RPAREN => (advance (); List.rev acc)
        | T.COMMA =>
            (advance ();
             case !cur of
               T.RPAREN => (advance (); List.rev acc)
             | _ => more (entity inExport :: acc))
        | _ => expectedOr ("`,` or `)`", ctx, leftUnread)
    in
      case !cur of
        T.RPAREN => (advance (); [])
      | T.COMMA => (advance (); expect (T.RPAREN, ctx); [])
      | _ => more [entity inExport]
    end

  fun impdecl () : A.import =
    let
      val s = mark ()
      val () = expect (T.IMPORT, "")
      val qualified = case !cur of T.VARID "qualified" => (advance (); true) | _ => false
      val name = modid "after `import`"
      (* `import M qualified` (ImportQualifiedPost) *)
      val qualified =
        case !cur of
          T.VARID "qualified" =>
            if not (on HsLanguage.ImportQualifiedPost) then (leave (HsLanguage.One "ImportQualifiedPost"); qualified)
            else if qualified then fail "`qualified` twice in an import"
            else (advance (); true)
        | _ => qualified
      val as_ = case !cur of T.VARID "as" => (advance (); SOME (modid "after `as`")) | _ => NONE
      val hiding = case !cur of T.VARID "hiding" => (advance (); true) | _ => false
      val spec =
        case !cur of
          T.LPAREN => SOME (entityList false)
        | _ => if hiding then expected ("`(`", "after `hiding`") else NONE
    in
      A.Import (ann s, {qualified = qualified, module = name, as_ = as_, hiding = hiding, spec = spec})
    end

  datatype top = TImp of A.import | TDec of A.decl

  fun startsTop t =
    startsDecl t orelse
    (case t of
       T.IMPORT => true | T.TYPE => true | T.DATA => true | T.NEWTYPE => true
     | T.CLASS => true | T.INSTANCE => true | T.DEFAULT => true | T.FOREIGN => true
     | T.DERIVING => on HsLanguage.StandaloneDeriving
     | _ => false)

  fun body () : A.import list * A.decl list =
    let
      fun item () = case !cur of T.IMPORT => TImp (impdecl ()) | _ => TDec (topdecl ())
      val tops = block ("a declaration", "the body of the module", startsTop, item)
      fun split ([], is, ds) = (List.rev is, List.rev ds)
        | split (TImp i :: r, is, []) = split (r, i :: is, [])
        | split (TImp (A.Import (a, _)) :: _, _, _ :: _) = failAt (a, "an import after a declaration of the module")
        | split (TDec d :: r, is, ds) = split (r, is, d :: ds)
      val (is, ds) = split (tops, [], [])
    in
      (is, infixGadt ds)
    end

  (* the end of the input, whose trivia the module's last token holds *)
  fun theEnd () =
    case !cur of
      T.EOF => note (T.EOF, fn () => let val a = L.currentStart () in {trivia = L.trivia (), start = a, stop = a} end)
    | T.RBRACE => fail "a `}` that no `{` opened"
    (* a top-level `deriving`, which StandaloneDeriving allows *)
    | _ => expectedOr ("the end of the module", "",
                       fn T.DERIVING => SOME (HsLanguage.One "StandaloneDeriving")
                        | T.VARID "via" => SOME (HsLanguage.One "DerivingVia")
                        | T.DEFAULT => if on HsLanguage.DefaultSignatures then NONE else SOME (HsLanguage.One "DefaultSignatures")
                        | t => leftUnread t)

  fun moduleTop () : A.module =
    let val s = mark ()
    in
      case !cur of
        T.MODULE =>
          (advance ();
           let
             val name = modid "after `module`"
             val exports = case !cur of T.LPAREN => SOME (entityList true) | _ => NONE
             val () = expect (T.WHERE, "after the header of the module")
             val (imports, decls) = body ()
           in
             theEnd ();
             A.Module (ann s, {name = SOME name, exports = exports, imports = imports, decls = decls})
           end)
      | T.EOF => (theEnd (); A.Module (ann s, {name = NONE, exports = NONE, imports = [], decls = []}))
      | _ =>
          let val (imports, decls) = body ()
          in theEnd (); A.Module (ann s, {name = NONE, exports = NONE, imports = imports, decls = decls}) end
    end

  fun run ({lexer = {language = lang}, annotations} : options, f, items, traced) =
    (mode := annotations; file := (if f = "" then "<input>" else f);
     language := lang; dotted := HsLanguage.has (lang, HsLanguage.HierarchicalModules); leftOver := NONE;
     lexicalNeg := HsLanguage.has (lang, HsLanguage.LexicalNegation);
     numDecimals := HsLanguage.has (lang, HsLanguage.NumDecimals);
     seq := 0; pending := []; tracing := traced; trace := []; stopArrow := false; gadtOps := [];
     starts := (case annotations of Bare => Array.array (0, 0) | _ => Array.array (2 * Vector.length items + 64, 0));
     L.start (!file, items, lang);
     let val m = moduleTop ()
     in
       pending := []; starts := Array.array (0, 0);
       (m, List.rev (!trace) before trace := [])
     end)

  fun parse (opts, f, items) = #1 (run (opts, f, items, false))
  fun parseTraced (opts, f, items) = run (opts, f, items, true)

  fun parseFile (opts : options, f, bytes) =
    let
      val text = if HsLiterate.isLiterate f then HsLiterate.unlit (f, bytes) else bytes
    in
      parse (opts, f, HsLexer.tokens (#lexer opts, f, text))
    end
end
