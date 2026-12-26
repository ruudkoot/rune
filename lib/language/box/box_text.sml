(* The text as S-expressions (Sexpr): writing makes the tree and then lays it out,
   reading takes the tree apart by its spans.

   Implements: BOX_TEXT *)
structure BoxText :> BOX_TEXT =
struct
  open Box

  exception Error of string

  val atom = Sexpr.Atom
  val list = Sexpr.List
  fun form (word, es) = list (atom word :: es)
  fun number n = atom (String.map (fn #"~" => #"-" | c => c) (Int.toString n))

  (* ---- Names ---- *)

  fun letter c = Char.isAlpha c orelse c = #"_" orelse Char.ord c >= 128
  fun within c = letter c orelse Char.isDigit c orelse Char.contains ".'?!-+*/<>=&|^~$%" c

  fun plain s = s <> "" andalso letter (String.sub (s, 0)) andalso CharVector.all within s

  (* The words that stand for something where a name could. *)
  val typeWords = ["any", "box", "lazy", "forall", "bound"]

  fun name s = if plain s then atom s else Sexpr.Str s
  fun typeName s = if List.exists (fn w => w = s) typeWords then Sexpr.Str s else name s
  (* A constructor where a word is an alternative to it. *)
  fun conName word s = if s = word then Sexpr.Str s else name s

  (* What stands before the point of a variable. *)
  fun stem s = if plain s then s else "v"

  fun variable (s, n) = stem s ^ "." ^ Int.toString n

  (* ---- Types ---- *)

  (* The nth variable that a forall or a declaration binds, from outside. *)
  fun levelName n =
    let val letter = String.str (Char.chr (Char.ord #"a" + n mod 26))
    in "'" ^ letter ^ (if n < 26 then "" else Int.toString (n div 26))
    end

  fun kind Star = atom "*"
    | kind (Arrow (k, l)) =
        let
          fun arrow (Arrow (k, l)) = kind k :: arrow l
            | arrow Star = [atom "*"]
        in form ("->", kind k :: arrow l)
        end

  fun typaram (n, Star) = atom (levelName n)
    | typaram (n, k) = list [atom (levelName n), kind k]

  (* `tyvar` names a type variable of the term, `depth` counts the variables that are
     bound around the type. *)
  fun ty tyvar depth t =
    let
      val go = ty tyvar depth
      fun arrow (TArrow (a, b)) = go a :: arrow b
        | arrow t = [go t]
      fun foralls (n, TForall (k, b)) = let val (ps, body) = foralls (n + 1, b) in (typaram (n, k) :: ps, body) end
        | foralls (n, t) = ([], ty tyvar n t)
    in
      case t of
        TVar v => atom ("'" ^ variable (tyvar v, v))
      | TBound i => if 0 <= i andalso i < depth then atom (levelName (depth - 1 - i)) else form ("bound", [number i])
      | TCon c => typeName c
      | TApp _ => let val (f, args) = spine t in list (map go (f :: args)) end
      | TArrow _ => form ("->", arrow t)
      | TForall _ => let val (ps, body) = foralls (depth, t) in form ("forall", [list ps, body]) end
      | TLazy t => form ("lazy", [go t])
      | TBox => atom "box"
      | TAny => atom "any"
    end

  (* ---- Terms ---- *)

  (* The names of the variables that a term binds. *)
  fun namesOf e =
    let
      fun binder ({var, name, ...} : binder, (vs, ts)) = (IntMap.insert (vs, var, name), ts)
      fun param (ValueParam b, m) = binder (b, m)
        | param (TypeParam {var, name, ...}, (vs, ts)) = (vs, IntMap.insert (ts, var, name))
      fun function ({var, name, params, ...} : exp function, (vs, ts)) =
        List.foldl param (IntMap.insert (vs, var, name), ts) params
      fun bound (e, m) =
        case e of
          Fn {params, ...} => List.foldl param m params
        | Let {binder = b, ...} => binder (b, m)
        | Match {branches, ...} => List.foldl (fn (b, m) => List.foldl binder m (#binders b)) m branches
        | Fix {functions, ...} => List.foldl function m functions
        | Cofix {functions, ...} => List.foldl function m functions
        | _ => m
    in fold bound (IntMap.empty, IntMap.empty) e
    end

  fun real w =
    let
      val buf = CharBuf.new 32
      val () = Sexpr.pushReal (buf, realOfBits w)
      val text = CharBuf.toString buf
    in
      if (case Sexpr.decodeReal text of SOME r => bitsOfReal r = w | NONE => false) then text
      else "0x" ^ Word64.toString w
    end

  fun exp e =
    let
      val (values, types) = namesOf e
      fun find m v = Option.getOpt (IntMap.find (m, v), "")
      val ty = ty (find types) 0
      fun named (v, s, rest) = atom (variable (s, v)) :: (if plain s then rest else Sexpr.Str s :: rest)
      fun binder ({var, name, ty = t} : binder) = list (named (var, name, [ty t]))
      fun param (ValueParam b) = binder b
        | param (TypeParam {var, name, kind = k}) =
            form ("type", atom ("'" ^ variable (name, var)) :: (if plain name then [] else [Sexpr.Str name])
                          @ (case k of Star => [] | _ => [kind k]))
      fun go e =
        case e of
          Var v => atom (variable (find values v, v))
        | Const c => if plain c then atom ("@" ^ c) else Sexpr.Str c
        | Box => atom "box"
        | Literal (Number n, t) => form ("number", [ty t, atom (String.map (fn #"~" => #"-" | c => c) (IntInf.toString n))])
        | Literal (Real w, t) => form ("real", [ty t, atom (real w)])
        | Literal (Text s, t) => form ("text", [ty t, Sexpr.Str s])
        | Fn {params, result, body} => form ("fn", [list (map param params), ty result, go body])
        | App (f, args) => list (go f :: map (fn ValueArg a => go a | TypeArg t => form ("type", [ty t])) args)
        | Let _ => let val (bs, body) = lets e in form ("let", [list bs, body]) end
        | Con {con, types, fields} => form ("con", name con :: list (map ty types) :: map go fields)
        | Field {con, index, subject} => form ("field", [name con, number index, go subject])
        | Match {subject, result, branches, default} =>
            form ("match", go subject :: ty result
                           :: map (fn {con, binders, body} => list [conName "else" con, list (map binder binders), go body]) branches
                           @ (case default of SOME e => [form ("else", [go e])] | NONE => []))
        | Fix {functions, body} => form ("fix", [list (map functionOf functions), go body])
        | Cofix {functions, body} => form ("cofix", [list (map functionOf functions), go body])
        | Array {ty = t, elements, default} =>
            form ("array", ty t :: list (map go elements) :: (case default of SOME e => [go e] | NONE => []))
        | Delay e => form ("delay", [go e])
        | Force e => form ("force", [go e])
        | Cast {from, to, deep, subject} =>
            form (if deep then "cast-at-depth" else "cast", [ty from, ty to, go subject])
        | Unreachable t => form ("unreachable", [ty t])
      and lets (Let {binder = {var, name, ty = t}, value, body}) =
            let val (bs, body) = lets body
            in (list (named (var, name, [ty t, go value])) :: bs, body)
            end
        | lets e = ([], go e)
      and functionOf {var, name, params, result, body} =
        list (named (var, name, [list (map param params), ty result, go body]))
    in go e
    end

  (* ---- Declarations ---- *)

  fun mask slots =
    atom (":" ^ String.implode (map (fn Value => #"v" | Type => #"t" | Erased => #"e") slots))

  fun viewOf v =
    case v of
      Natural => atom "natural"
    | Integer => atom "integer"
    | Positive => atom "positive"
    | BinaryNatural => atom "binary-natural"
    | BinaryInteger => atom "binary-integer"
    | Truth n => form ("truth", [number n])
    | Fixed {bits, signed} => form ("fixed", [number bits, atom (if signed then "signed" else "unsigned")])
    | Float => atom "float"
    | String => atom "string"
    | Vector => atom "vector"

  fun view NONE = []
    | view (SOME v) = [form ("view", [viewOf v])]

  fun typarams ks = list (ListPair.map typaram (List.tabulate (List.length ks, fn i => i), ks))

  fun noVar _ = ""

  fun decl d =
    case d of
      Data {name = n, params, mask = m, coinductive, view = v, constructors} =>
        form ("data",
              [typeName n, mask m, typarams params] @ (if coinductive then [atom "coinductive"] else []) @ view v
              @ map (fn {name = c, mask = m, fields} =>
                       list (conName "view" c :: mask m :: map (ty noVar (List.length params)) fields)) constructors)
    | Alias {name = n, params, body} =>
        form ("alias", [typeName n, typarams params, ty noVar (List.length params) body])
    | Abstract {name = n, params, mask = m, view = v} => form ("abstract", [typeName n, mask m, typarams params] @ view v)
    | Define {name = n, mask = m, ty = t, body} => form ("define", [name n, mask m, ty noVar 0 t, exp body])
    | Extern {name = n, mask = m, ty = t, symbol} => form ("extern", [name n, mask m, ty noVar 0 t, Sexpr.Str symbol])
    | Axiom {name = n, mask = m, ty = t} => form ("axiom", [name n, mask m, ty noVar 0 t])

  (* ---- Laying out ---- *)

  val width = 110

  (* A tree with its width on one line. *)
  datatype sized = Leaf of int * string | Node of int * sized list

  fun widthOf (Leaf (n, _)) = n
    | widthOf (Node (n, _)) = n

  fun sized e =
    case e of
      Sexpr.Atom s => Leaf (String.size s, s)
    | Sexpr.Str _ => let val s = Sexpr.toString e in Leaf (String.size s, s) end
    | Sexpr.List es =>
        let val es = map sized es
        in Node (List.foldl (fn (e, n) => widthOf e + 1 + n) (if List.null es then 2 else 1) es, es)
        end

  (* How many parts of a form of this word stay on its line where the whole does not
     fit, and whether the last of them may go on below. *)
  fun kept (Leaf (_, w)) =
        if w = "fn" orelse w = "match" then (3, false)
        else if w = "define" then (4, false)
        else if w = "let" orelse w = "fix" orelse w = "cofix" then (2, true)
        else (0, false)
    | kept _ = (0, false)

  (* A form that does not fit on the rest of its line keeps on it what does, and puts
     the others below, each on a line of its own. *)
  fun layout (buf, e) =
    let
      fun push s = CharBuf.pushString (buf, s)
      fun line indent = push ("\n" ^ CharVector.tabulate (indent, fn _ => #" "))
      fun flat (Leaf (_, s)) = push s
        | flat (Node (_, es)) = (push "("; flats es; push ")")
      and flats [] = ()
        | flats [e] = flat e
        | flats (e :: es) = (flat e; push " "; flats es)
      (* `e` from the column `at`, with `after` brackets that close behind it *)
      fun go (at, after) e =
        if at + widthOf e + after <= width then flat e
        else
          case e of
            Leaf (_, s) => push s
          | Node (_, []) => push "()"
          | Node (_, e :: es) =>
              let
                val (n, last) = kept e
                val indent = case e of Leaf _ => at + 2 | Node _ => at + 1
              in
                push "(";
                go (at + 1, if List.null es then after + 1 else 0) e;
                (case (e, last, es) of
                   (Leaf _, true, e' :: es) =>
                     (push " "; go (at + 2 + widthOf e, 0) e'; below (indent, after + 1) es)
                 | (Leaf _, _, _) => rest (indent, at + 1 + widthOf e, after + 1, if n = 0 then ~1 else n - 1) es
                 | (Node _, _, _) => below (indent, after + 1) es);
                push ")"
              end
      (* the others on the line, which is written up to `at`, but `n` at the most if
         that is not below 0 *)
      and rest (indent, at, after, n) es =
        case es of
          [] => ()
        | e :: es' =>
            if n <> 0 andalso at + 1 + widthOf e + (if List.null es' then after else 0) <= width then
              (push " "; flat e; rest (indent, at + 1 + widthOf e, after, n - 1) es')
            else below (indent, after) es
      and below (indent, after) es =
        case es of
          [] => ()
        | [e] => (line indent; go (indent, after) e)
        | e :: es => (line indent; go (indent, 0) e; below (indent, after) es)
    in go (0, 0) (sized e)
    end

  fun laid es =
    let val buf = CharBuf.new 4096
    in List.app (fn e => (layout (buf, e); CharBuf.pushChar (buf, #"\n"))) es; CharBuf.toString buf
    end

  fun show ({decls, main} : program) =
    laid (map decl decls @ (case main of SOME e => [form ("main", [exp e])] | NONE => []))

  fun chomp s = String.substring (s, 0, String.size s - 1)

  fun showDecl d = chomp (laid [decl d])
  fun showExp e = chomp (laid [exp e])
  fun showType t = Sexpr.toString (ty noVar 0 t)
  fun showKind k = Sexpr.toString (kind k)

  (* ---- Reading ---- *)

  val config : Sexpr.config =
    let val most = Option.getOpt (Int.maxInt, 0x3FFFFFFF)
    in {lineComment = SOME #";", blockComment = NONE, allowBrackets = false, maxDepth = most, maxNodes = most,
        maxStringBytes = most}
    end

  fun fail (span : SourcePos.span, what) =
    raise Error (Int.toString (#line (#startPos span)) ^ ":" ^ Int.toString (#column (#startPos span)) ^ ": " ^ what)

  fun spanOf e =
    case e of
      Sexpr.SAtom (s, _) => s
    | Sexpr.SStr (s, _) => s
    | Sexpr.SList (s, _) => s

  fun wanted (e, what) = fail (spanOf e, what ^ " is wanted here")

  fun integer (e, what) =
    case e of
      Sexpr.SAtom (_, s) =>
        (case (if s = "" orelse s = "-" then NONE else IntInf.fromString (String.map (fn #"-" => #"~" | c => c) s)) of
           SOME n =>
             if CharVector.all (fn c => Char.isDigit c orelse c = #"-") s then n else wanted (e, what)
         | NONE => wanted (e, what))
    | _ => wanted (e, what)

  fun small (e, what) =
    IntInf.toInt (integer (e, what)) handle Overflow => fail (spanOf e, "a number that is too large")

  fun readName e =
    case e of
      Sexpr.SStr (_, s) => s
    | Sexpr.SAtom (_, s) => if plain s then s else wanted (e, "a name")
    | _ => wanted (e, "a name")

  (* `NAME.3` or `'NAME.3` as its name and its number *)
  fun split (s, first) =
    let
      val from = String.size first
      val (stem, digits) = Substring.splitr (fn c => c <> #".") (Substring.extract (s, from, NONE))
      val stem = Substring.string stem
      val digits = Substring.string digits
    in
      if stem = "" orelse digits = "" orelse not (CharVector.all (fn c => Char.isDigit c orelse c = #"~") digits) then NONE
      else
        case Int.fromString digits of
          SOME n => SOME (String.substring (stem, 0, String.size stem - 1), n)
        | NONE => NONE
    end
    handle Overflow => NONE

  fun readVariable first e =
    case e of
      Sexpr.SAtom (_, s) =>
        if String.isPrefix first s andalso (first = "'" orelse letter (String.sub (s, 0)))
        then (case split (s, first) of SOME v => v | NONE => wanted (e, "a variable"))
        else wanted (e, "a variable")
    | _ => wanted (e, "a variable")

  fun readKind e =
    case e of
      Sexpr.SAtom (_, "*") => Star
    | Sexpr.SList (_, Sexpr.SAtom (_, "->") :: ks) =>
        (case List.rev ks of
           last :: (ks as _ :: _) => List.foldl (fn (k, l) => Arrow (readKind k, l)) (readKind last) ks
         | _ => wanted (e, "a kind"))
    | _ => wanted (e, "a kind")

  fun readTyparam e =
    let
      fun bound s = String.isPrefix "'" s andalso String.size s > 1 andalso not (Char.contains s #".")
    in
      case e of
        Sexpr.SAtom (_, s) => if bound s then (s, Star) else wanted (e, "a type variable")
      | Sexpr.SList (_, [Sexpr.SAtom (_, s), k]) => if bound s then (s, readKind k) else wanted (e, "a type variable")
      | _ => wanted (e, "a type variable")
    end

  fun readTyparams e =
    case e of
      Sexpr.SList (_, ps) => map readTyparam ps
    | _ => wanted (e, "the list of the type variables")

  (* `scope` holds the names bound around, the nearest first. *)
  fun readTy scope e =
    let
      fun find (_, []) = fail (spanOf e, "a type variable that nothing binds")
        | find (i, s :: scope) = if Sexpr.stripSpans e = Sexpr.Atom s then TBound i else find (i + 1, scope)
    in
      case e of
        Sexpr.SStr (_, s) => TCon s
      | Sexpr.SAtom (_, "any") => TAny
      | Sexpr.SAtom (_, "box") => TBox
      | Sexpr.SAtom (_, s) =>
          if String.isPrefix "'" s then
            if Char.contains s #"." then TVar (#2 (readVariable "'" e)) else find (0, scope)
          else if plain s andalso not (List.exists (fn w => w = s) typeWords) then TCon s
          else wanted (e, "a type")
      | Sexpr.SList (_, Sexpr.SAtom (_, "->") :: ts) =>
          (case List.rev ts of
             last :: (ts as _ :: _) => List.foldl (fn (a, b) => TArrow (readTy scope a, b)) (readTy scope last) ts
           | _ => wanted (e, "a type"))
      | Sexpr.SList (_, [Sexpr.SAtom (_, "forall"), ps, body]) =>
          let val ps = readTyparams ps
          in List.foldr (fn ((_, k), t) => TForall (k, t)) (readTy (List.foldl (fn ((s, _), scope) => s :: scope) scope ps) body) ps
          end
      | Sexpr.SList (_, [Sexpr.SAtom (_, "lazy"), t]) => TLazy (readTy scope t)
      | Sexpr.SList (_, [Sexpr.SAtom (_, "bound"), n]) => TBound (small (n, "a number"))
      | Sexpr.SList (_, f :: (args as _ :: _)) => apply (readTy scope f, map (readTy scope) args)
      | _ => wanted (e, "a type")
    end

  val readType = readTy []

  fun readList what e =
    case e of
      Sexpr.SList (_, es) => es
    | _ => wanted (e, what)

  (* A variable with its name, and the `parts` forms that follow. *)
  fun readNamed (parts, what) e =
    case readList what e of
      v :: es =>
        let val (stem, n) = readVariable "" v
        in
          case es of
            Sexpr.SStr (_, s) :: rest =>
              if List.length rest = parts then (n, s, rest) else (n, stem, es)
          | _ => (n, stem, es)
        end
    | [] => wanted (e, what)

  fun readBinder e : binder =
    case readNamed (1, "a variable and its type") e of
      (v, s, [t]) => {var = v, name = s, ty = readType t}
    | _ => wanted (e, "a variable and its type")

  fun readParam e =
    case e of
      Sexpr.SList (_, Sexpr.SAtom (_, "type") :: v :: rest) =>
        let
          val (stem, n) = readVariable "'" v
          val (s, rest) =
            case rest of
              Sexpr.SStr (_, s) :: rest => (s, rest)
            | _ => (stem, rest)
          val k =
            case rest of
              [] => Star
            | [k] => readKind k
            | _ => wanted (e, "a type variable and its kind")
        in TypeParam {var = n, name = s, kind = k}
        end
    | _ => ValueParam (readBinder e)

  fun readReal e =
    case e of
      Sexpr.SAtom (_, s) =>
        (case (if String.isPrefix "0x" s then Word64.fromString (String.extract (s, 2, NONE))
               else Option.map bitsOfReal (Sexpr.decodeReal s)) of
           SOME w => w
         | NONE => wanted (e, "a real number"))
    | _ => wanted (e, "a real number")

  fun readExp e =
    case e of
      Sexpr.SStr (_, s) => Const s
    | Sexpr.SAtom (_, "box") => Box
    | Sexpr.SAtom (_, s) =>
        if String.isPrefix "@" s then
          let val c = String.extract (s, 1, NONE)
          in if plain c then Const c else wanted (e, "a constant")
          end
        else Var (#2 (readVariable "" e))
    | Sexpr.SList (_, []) => wanted (e, "a term")
    | Sexpr.SList (_, f :: args) =>
        (case (f, args) of
           (Sexpr.SAtom (_, "number"), [t, n]) => Literal (Number (integer (n, "a number")), readType t)
         | (Sexpr.SAtom (_, "real"), [t, r]) => Literal (Real (readReal r), readType t)
         | (Sexpr.SAtom (_, "text"), [t, Sexpr.SStr (_, s)]) => Literal (Text s, readType t)
         | (Sexpr.SAtom (_, "fn"), [ps, t, b]) =>
             Fn {params = map readParam (readList "the list of the parameters" ps), result = readType t, body = readExp b}
         | (Sexpr.SAtom (_, "let"), [bs, b]) =>
             List.foldr
               (fn (b, body) =>
                  case readNamed (2, "a variable, its type and its value") b of
                    (v, s, [t, e]) => Let {binder = {var = v, name = s, ty = readType t}, value = readExp e, body = body}
                  | _ => wanted (b, "a variable, its type and its value"))
               (readExp b) (readList "the list of the bindings" bs)
         | (Sexpr.SAtom (_, "con"), c :: ts :: es) =>
             Con {con = readName c, types = map readType (readList "the list of the type arguments" ts),
                  fields = map readExp es}
         | (Sexpr.SAtom (_, "field"), [c, i, e]) =>
             Field {con = readName c, index = small (i, "a number"), subject = readExp e}
         | (Sexpr.SAtom (_, "match"), s :: t :: bs) => readMatch (s, t, bs)
         | (Sexpr.SAtom (_, "fix"), [fs, b]) =>
             Fix {functions = map readFunction (readList "the list of the functions" fs), body = readExp b}
         | (Sexpr.SAtom (_, "cofix"), [fs, b]) =>
             Cofix {functions = map readFunction (readList "the list of the functions" fs), body = readExp b}
         | (Sexpr.SAtom (_, "array"), t :: es :: d) =>
             Array {ty = readType t, elements = map readExp (readList "the list of the elements" es),
                    default = (case d of [] => NONE | [d] => SOME (readExp d) | _ => wanted (e, "one default"))}
         | (Sexpr.SAtom (_, "delay"), [e]) => Delay (readExp e)
         | (Sexpr.SAtom (_, "force"), [e]) => Force (readExp e)
         | (Sexpr.SAtom (_, "cast"), [t, u, e]) => Cast {from = readType t, to = readType u, deep = false, subject = readExp e}
         | (Sexpr.SAtom (_, "cast-at-depth"), [t, u, e]) =>
             Cast {from = readType t, to = readType u, deep = true, subject = readExp e}
         | (Sexpr.SAtom (_, "unreachable"), [t]) => Unreachable (readType t)
         | (Sexpr.SAtom (s, w), _) =>
             if w = "box" orelse String.isPrefix "@" w orelse Char.contains w #"." then App (readExp f, map readArg args)
             else fail (s, "no form of a term starts so, or not with as many parts: " ^ w)
         | _ => App (readExp f, map readArg args))

  and readArg e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "type"), t]) => TypeArg (readType t)
    | _ => ValueArg (readExp e)

  and readMatch (s, t, bs) =
    let
      fun branches [] = ([], NONE)
        | branches [Sexpr.SList (_, [Sexpr.SAtom (_, "else"), e])] = ([], SOME (readExp e))
        | branches (b :: bs) =
            (case b of
               Sexpr.SList (_, [c, xs, e]) =>
                 let
                   val branch =
                     {con = readName c, binders = map readBinder (readList "the list of the fields" xs), body = readExp e}
                   val (bs, default) = branches bs
                 in (branch :: bs, default)
                 end
             | _ => wanted (b, "a branch"))
      val (branches, default) = branches bs
    in Match {subject = readExp s, result = readType t, branches = branches, default = default}
    end

  and readFunction e =
    case readNamed (3, "a function") e of
      (v, s, [ps, t, b]) =>
        {var = v, name = s, params = map readParam (readList "the list of the parameters" ps), result = readType t,
         body = readExp b}
    | _ => wanted (e, "a function")

  fun readMask e =
    let
      fun slot c =
        case c of
          #"v" => Value
        | #"t" => Type
        | #"e" => Erased
        | _ => wanted (e, "a mask")
    in
      case e of
        Sexpr.SAtom (_, s) =>
          if String.isPrefix ":" s then map slot (String.explode (String.extract (s, 1, NONE))) else wanted (e, "a mask")
      | _ => wanted (e, "a mask")
    end

  fun readView e =
    case Sexpr.stripSpans e of
      Sexpr.Atom "natural" => Natural
    | Sexpr.Atom "integer" => Integer
    | Sexpr.Atom "positive" => Positive
    | Sexpr.Atom "binary-natural" => BinaryNatural
    | Sexpr.Atom "binary-integer" => BinaryInteger
    | Sexpr.Atom "float" => Float
    | Sexpr.Atom "string" => String
    | Sexpr.Atom "vector" => Vector
    | _ =>
        (case e of
           Sexpr.SList (_, [Sexpr.SAtom (_, "truth"), n]) => Truth (small (n, "a number"))
         | Sexpr.SList (_, [Sexpr.SAtom (_, "fixed"), n, Sexpr.SAtom (_, "signed")]) =>
             Fixed {bits = small (n, "a number"), signed = true}
         | Sexpr.SList (_, [Sexpr.SAtom (_, "fixed"), n, Sexpr.SAtom (_, "unsigned")]) =>
             Fixed {bits = small (n, "a number"), signed = false}
         | _ => wanted (e, "a view"))

  fun viewed es =
    case es of
      Sexpr.SList (_, [Sexpr.SAtom (_, "view"), v]) :: es => (SOME (readView v), es)
    | _ => (NONE, es)

  fun readTypeName e =
    case e of
      Sexpr.SAtom (_, s) => if List.exists (fn w => w = s) typeWords then wanted (e, "a name") else readName e
    | _ => readName e

  fun scopeOf ps = List.foldl (fn ((s, _), scope) => s :: scope) [] ps

  fun readDecl e =
    case e of
      Sexpr.SList (_, Sexpr.SAtom (_, "data") :: n :: m :: ps :: rest) =>
        let
          val ps = readTyparams ps
          val scope = scopeOf ps
          val (coinductive, rest) =
            case rest of
              Sexpr.SAtom (_, "coinductive") :: rest => (true, rest)
            | _ => (false, rest)
          val (view, rest) = viewed rest
          fun constructor c =
            case c of
              Sexpr.SList (_, n :: m :: ts) => {name = readName n, mask = readMask m, fields = map (readTy scope) ts}
            | _ => wanted (c, "a constructor")
        in
          Data {name = readTypeName n, params = map #2 ps, mask = readMask m, coinductive = coinductive, view = view,
                constructors = map constructor rest}
        end
    | Sexpr.SList (_, [Sexpr.SAtom (_, "alias"), n, ps, t]) =>
        let val ps = readTyparams ps
        in Alias {name = readTypeName n, params = map #2 ps, body = readTy (scopeOf ps) t}
        end
    | Sexpr.SList (_, Sexpr.SAtom (_, "abstract") :: n :: m :: ps :: rest) =>
        (case viewed rest of
           (view, []) => Abstract {name = readTypeName n, params = map #2 (readTyparams ps), mask = readMask m, view = view}
         | _ => wanted (e, "a declaration"))
    | Sexpr.SList (_, [Sexpr.SAtom (_, "define"), n, m, t, b]) =>
        Define {name = readName n, mask = readMask m, ty = readType t, body = readExp b}
    | Sexpr.SList (_, [Sexpr.SAtom (_, "extern"), n, m, t, Sexpr.SStr (_, s)]) =>
        Extern {name = readName n, mask = readMask m, ty = readType t, symbol = s}
    | Sexpr.SList (_, [Sexpr.SAtom (_, "axiom"), n, m, t]) => Axiom {name = readName n, mask = readMask m, ty = readType t}
    | _ => wanted (e, "a declaration")

  fun forms text =
    Sexpr.parseAllSpannedWith config NONE text handle Sexpr.ParseError (span, what) => fail (span, what)

  fun parse text : program =
    let
      fun go (es, decls) =
        case es of
          [] => {decls = List.rev decls, main = NONE}
        | [Sexpr.SList (_, [Sexpr.SAtom (_, "main"), e])] => {decls = List.rev decls, main = SOME (readExp e)}
        | e :: es => go (es, readDecl e :: decls)
    in go (forms text, [])
    end

  fun one read text =
    case forms text of
      [e] => read e
    | _ => raise Error "1:1: one form is wanted"

  val parseExp = one readExp
  val parseType = one readType
end
