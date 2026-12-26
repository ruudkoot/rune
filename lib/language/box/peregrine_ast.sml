(* The reader goes over the tree that Sexpr makes, with its places; the writer
   makes the text at once, since a program is large and its tree is of no other
   use.

   Implements: PEREGRINE_AST *)
structure PeregrineAst :> PEREGRINE_AST =
struct
  datatype modpath =
      File of string list
    | Bound of string list * string * int
    | Dot of modpath * string

  type kername = modpath * string
  type inductive = {block : kername, index : int}
  type name = string option
  type 'term function = {name : name, body : 'term, principal : int}

  datatype term =
      Box
    | Rel of int
    | Named of string
    | Evar of int * term list
    | Lambda of name * term
    | LetIn of name * term * term
    | App of term * term
    | Const of kername
    | Construct of inductive * int * term list
    | Case of {inductive : inductive, params : int, subject : term, branches : (name list * term) list}
    | Proj of {inductive : inductive, params : int, field : int, subject : term}
    | Fix of term function list * int
    | CoFix of term function list * int
    | Int of IntInf.int
    | Float of Word64.word
    | String of string
    | Array of {default : term, elements : term list}
    | Lazy of term
    | Force of term

  datatype box_type =
      TBox
    | TAny
    | TArr of box_type * box_type
    | TApp of box_type * box_type
    | TVar of int
    | TInd of inductive
    | TConst of kername

  datatype recursivity = Finite | CoFinite | BiFinite
  datatype elimination = IntoSProp | IntoPropSProp | IntoSetPropSProp | IntoAny

  type 'body block = {finite : recursivity, params : int, bodies : 'body list}
  type body =
    {name : string, propositional : bool, elimination : elimination,
     constructors : (string * int) list, projections : string list}
  type type_var = {name : name, logical : bool, arity : bool, sort : bool}
  type typed_body =
    {name : string, propositional : bool, elimination : elimination, params : type_var list,
     constructors : {name : string, fields : (name * box_type) list, arity : int} list,
     projections : (string * box_type) list}

  datatype decl = Constant of term option | Inductive of body block
  datatype typed_decl =
      TypedConstant of {params : name list, ty : box_type, body : term option}
    | TypedInductive of typed_body block
    | Alias of (type_var list * box_type) option

  datatype program =
      Untyped of (kername * decl) list * term option
    | Typed of {name : kername, deps : bool, decl : typed_decl} list * term option

  exception Error of string

  val blanks = Substring.dropl Char.isSpace

  fun recognise start =
    case Substring.getc (blanks (Substring.full start)) of
      SOME (#"(", rest) =>
        let val word = Substring.string (Substring.takel Char.isAlphaNum (blanks rest))
        in word = "Untyped" orelse word = "Typed"
        end
    | _ => false

  (* The words of the types without arguments. *)
  val recursivities = [("Finite", Finite), ("CoFinite", CoFinite), ("BiFinite", BiFinite)]
  val eliminations =
    [("IntoSProp", IntoSProp), ("IntoPropSProp", IntoPropSProp), ("IntoSetPropSProp", IntoSetPropSProp), ("IntoAny", IntoAny)]
  val truths = [("true", true), ("false", false)]

  (* ---- Floating-point numbers ----
     The format has the mantissa and the exponent of the number m * 2^e, with 53
     bits in m but for the numbers below the normal ones, whose e is -1074. *)

  val op >> = Word64.>>
  val op << = Word64.<<
  infix 7 >> <<
  val hidden : Word64.word = 0wx10000000000000
  val inf : Word64.word = 0wx7FF0000000000000
  val nan : Word64.word = 0wx7FF8000000000000
  val lowest = ~1074

  fun signOf negative : Word64.word = if negative then 0wx8000000000000000 else 0w0

  datatype parts = NotANumber | Zero of bool | Infinity of bool | Finitely of bool * Word64.word * int

  fun partsOf w =
    let
      val negative = w >> 0w63 = 0w1
      val exponent = Word64.toInt ((w >> 0w52) mod 0w2048)
      val fraction = w mod hidden
    in
      if exponent = 2047 then if fraction = 0w0 then Infinity negative else NotANumber
      else if exponent > 0 then Finitely (negative, fraction + hidden, exponent - 1 + lowest)
      else if fraction = 0w0 then Zero negative
      else Finitely (negative, fraction, lowest)
    end

  (* The bits of m * 2^e, where they are written as above. *)
  fun finite (negative, m, e) =
    if m >= 1 andalso m < IntInf.pow (2, 53) andalso e >= lowest andalso e <= 971
       andalso (m >= IntInf.pow (2, 52) orelse e = lowest) then
      let
        val m = Word64.fromLargeInt m
        val biased = if m < hidden then 0w0 else Word64.fromInt (e - lowest + 1) << 0w52
      in
        SOME (signOf negative + biased + m mod hidden)
      end
    else NONE

  (* ---- Reading ---- *)

  val config : Sexpr.config =
    {lineComment = SOME #";", blockComment = NONE, allowBrackets = false, maxDepth = 100000000,
     maxNodes = valOf Int.maxInt, maxStringBytes = 1073741823}

  (* `s` with each `\ddd` in it as `\xHH;`, which Sexpr knows. *)
  fun decimalEscapes s =
    let
      fun digit i = i < String.size s andalso Char.isDigit (String.sub (s, i))
      fun escape i = digit (i + 1) andalso digit (i + 2) andalso digit (i + 3)
      val buf = CharBuf.new (String.size s)
      fun go (from, i) =
        if i >= String.size s then CharBuf.pushSubstring (buf, Substring.extract (s, from, NONE))
        else if String.sub (s, i) <> #"\\" then go (from, i + 1)
        else if escape i then
          let val n = valOf (Int.fromString (String.substring (s, i + 1, 3)))
          in
            if n > 255 then go (from, i + 2)
            else
              (CharBuf.pushSubstring (buf, Substring.substring (s, from, i - from));
               CharBuf.pushString (buf, "\\x" ^ Int.fmt StringCvt.HEX n ^ ";");
               go (i + 4, i + 4))
          end
        else go (from, i + 2)
      fun any i =
        i < String.size s andalso (if String.sub (s, i) <> #"\\" then any (i + 1) else escape i orelse any (i + 2))
    in
      if any 0 then (go (0, 0); CharBuf.toString buf) else s
    end

  fun fail (span : SourcePos.span, what) = raise Error (SourcePos.formatPos (#startPos span) ^ ": " ^ what)

  fun expected (e, what) =
    fail (case e of Sexpr.SAtom (s, _) => s | Sexpr.SStr (s, _) => s | Sexpr.SList (s, _) => s, what ^ " is expected")

  fun readString e =
    case e of
      Sexpr.SStr (_, s) => s
    | _ => expected (e, "a string")

  (* A number: an optional sign and digits. *)
  fun readInteger e =
    let fun wrong () = expected (e, "a number")
    in
      case e of
        Sexpr.SAtom (_, s) =>
          let val digits = if String.isPrefix "-" s then String.extract (s, 1, NONE) else s
          in
            if digits <> "" andalso List.all Char.isDigit (String.explode digits) then
              let val n = valOf (IntInf.fromString digits) in if String.isPrefix "-" s then ~n else n end
            else wrong ()
          end
      | _ => wrong ()
    end

  (* A number of a place, a length or a level. *)
  fun readNat e =
    let val n = readInteger e
    in
      if n < 0 then expected (e, "a natural number")
      else IntInf.toInt n handle Overflow => expected (e, "a smaller number")
    end

  fun readWord (words, what) e =
    let fun wrong () = expected (e, what)
    in
      case e of
        Sexpr.SAtom (_, s) => (case List.find (fn (w, _) => w = s) words of SOME (_, x) => x | NONE => wrong ())
      | _ => wrong ()
    end

  val readBool = readWord (truths, "true or false")

  fun readList read e =
    case e of
      Sexpr.SList (_, es) => map read es
    | _ => expected (e, "a list")

  fun readPair (readA, readB) e =
    case e of
      Sexpr.SList (_, [a, b]) => (readA a, readB b)
    | _ => expected (e, "a pair")

  fun readOption read e =
    case e of
      Sexpr.SAtom (_, "None") => NONE
    | Sexpr.SList (_, [Sexpr.SAtom (_, "Some"), x]) => SOME (read x)
    | _ => expected (e, "None or (Some X)")

  fun readModpath e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "MPfile"), d]) => File (readList readString d)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "MPbound"), d, id, n]) => Bound (readList readString d, readString id, readNat n)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "MPdot"), m, id]) => Dot (readModpath m, readString id)
    | _ => expected (e, "a module: (MPfile D), (MPbound D ID N) or (MPdot M ID)")

  val readKername = readPair (readModpath, readString)

  fun readInductive e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "inductive"), k, n]) => {block = readKername k, index = readNat n}
    | _ => expected (e, "(inductive NAME N)")

  fun readName e =
    case e of
      Sexpr.SAtom (_, "nAnon") => NONE
    | Sexpr.SList (_, [Sexpr.SAtom (_, "nNamed"), id]) => SOME (readString id)
    | _ => expected (e, "nAnon or (nNamed ID)")

  fun readFloat e =
    case e of
      Sexpr.SAtom (_, "S754_nan") => nan
    | Sexpr.SList (_, [Sexpr.SAtom (_, "S754_zero"), s]) => signOf (readBool s)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "S754_infinity"), s]) => signOf (readBool s) + inf
    | Sexpr.SList (_, [Sexpr.SAtom (_, "S754_finite"), s, m, x]) =>
        let val exponent = readInteger x
        in
          case if IntInf.abs exponent > 2000 then NONE else finite (readBool s, readInteger m, IntInf.toInt exponent) of
            SOME w => w
          | NONE => expected (e, "a number of 64 bits, with 53 in its mantissa where it can have them,")
        end
    | _ => expected (e, "a floating-point number: S754_nan, (S754_zero S), (S754_infinity S) or (S754_finite S M E)")

  fun readTerm e =
    case e of
      Sexpr.SAtom (_, "tBox") => Box
    | Sexpr.SList (_, Sexpr.SAtom (_, word) :: es) =>
        (case (word, es) of
           ("tRel", [n]) => Rel (readNat n)
         | ("tVar", [id]) => Named (readString id)
         | ("tEvar", [n, ts]) => Evar (readNat n, readList readTerm ts)
         | ("tLambda", [x, t]) => Lambda (readName x, readTerm t)
         | ("tLetIn", [x, v, t]) => LetIn (readName x, readTerm v, readTerm t)
         | ("tApp", [f, a]) => App (readTerm f, readTerm a)
         | ("tConst", [k]) => Const (readKername k)
         | ("tConstruct", [i, n, ts]) => Construct (readInductive i, readNat n, readList readTerm ts)
         | ("tCase", [i, t, bs]) =>
             let val (i, n) = readPair (readInductive, readNat) i
             in Case {inductive = i, params = n, subject = readTerm t, branches = readList (readPair (readList readName, readTerm)) bs}
             end
         | ("tProj", [Sexpr.SList (_, [Sexpr.SAtom (_, "projection"), i, n, k]), t]) =>
             Proj {inductive = readInductive i, params = readNat n, field = readNat k, subject = readTerm t}
         | ("tProj", [p, _]) => expected (p, "(projection INDUCTIVE N N)")
         | ("tFix", [fs, n]) => Fix (readList readFunction fs, readNat n)
         | ("tCoFix", [fs, n]) => CoFix (readList readFunction fs, readNat n)
         | ("tPrim", [p]) => readPrimitive p
         | ("tLazy", [t]) => Lazy (readTerm t)
         | ("tForce", [t]) => Force (readTerm t)
         | _ => expected (e, "a term"))
    | _ => expected (e, "a term")

  and readFunction e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "def"), x, t, n]) => {name = readName x, body = readTerm t, principal = readNat n}
    | _ => expected (e, "(def NAME TERM N)")

  and readPrimitive e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "primInt"), n]) =>
        let val i = readInteger n
        in
          if IntInf.~>> (i, 0w62) = 0 orelse IntInf.~>> (i, 0w62) = ~1 then Int i
          else expected (n, "an integer of 63 bits")
        end
    | Sexpr.SList (_, [Sexpr.SAtom (_, "primFloat"), x]) => Float (readFloat x)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "primString"), s]) => String (readString s)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "primArray"), Sexpr.SList (_, [Sexpr.SAtom (_, "array_model"), d, ts])]) =>
        Array {default = readTerm d, elements = readList readTerm ts}
    | _ => expected (e, "(primInt N), (primFloat F), (primString S) or (primArray (array_model TERM (TERM ...)))")

  fun readType e =
    case e of
      Sexpr.SAtom (_, "TBox") => TBox
    | Sexpr.SAtom (_, "TAny") => TAny
    | Sexpr.SList (_, [Sexpr.SAtom (_, "TArr"), a, b]) => TArr (readType a, readType b)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "TApp"), a, b]) => TApp (readType a, readType b)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "TVar"), n]) => TVar (readNat n)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "TInd"), i]) => TInd (readInductive i)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "TConst"), k]) => TConst (readKername k)
    | _ => expected (e, "a type")

  fun readTypeVar e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "type_var_info"), x, l, a, s]) =>
        {name = readName x, logical = readBool l, arity = readBool a, sort = readBool s}
    | _ => expected (e, "(type_var_info NAME B B B)")

  val readElimination = readWord (eliminations, "IntoSProp, IntoPropSProp, IntoSetPropSProp or IntoAny")

  fun readBody e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "one_inductive_body"), id, p, k, cs, ps]) =>
        let
          fun constructor e =
            case e of
              Sexpr.SList (_, [Sexpr.SAtom (_, "constructor_body"), id, n]) => (readString id, readNat n)
            | _ => expected (e, "(constructor_body ID N)")
          fun projection e =
            case e of
              Sexpr.SList (_, [Sexpr.SAtom (_, "projection_body"), id]) => readString id
            | _ => expected (e, "(projection_body ID)")
        in
          {name = readString id, propositional = readBool p, elimination = readElimination k,
           constructors = readList constructor cs, projections = readList projection ps}
        end
    | _ => expected (e, "(one_inductive_body ID B ELIMINATION (CONSTRUCTOR ...) (PROJECTION ...))")

  fun readTypedBody e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "one_inductive_body"), id, p, k, vs, cs, ps]) =>
        let
          fun constructor e =
            let val ((name, fields), arity) = readPair (readPair (readString, readList (readPair (readName, readType))), readNat) e
            in {name = name, fields = fields, arity = arity}
            end
        in
          {name = readString id, propositional = readBool p, elimination = readElimination k, params = readList readTypeVar vs,
           constructors = readList constructor cs, projections = readList (readPair (readString, readType)) ps}
        end
    | _ => expected (e, "(one_inductive_body ID B ELIMINATION (TYPEVAR ...) (CONSTRUCTOR ...) (PROJECTION ...))")

  fun readBlock body e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "mutual_inductive_body"), f, n, bs]) =>
        {finite = readWord (recursivities, "Finite, CoFinite or BiFinite") f, params = readNat n, bodies = readList body bs}
    | _ => expected (e, "(mutual_inductive_body FINITE N (BODY ...))")

  fun readDecl e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "ConstantDecl"), Sexpr.SList (_, [Sexpr.SAtom (_, "constant_body"), t])]) =>
        Constant (readOption readTerm t)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "InductiveDecl"), b]) => Inductive (readBlock readBody b)
    | _ => expected (e, "(ConstantDecl (constant_body BODY)) or (InductiveDecl BLOCK)")

  fun readTypedDecl e =
    case e of
      Sexpr.SList (_, [Sexpr.SAtom (_, "ConstantDecl"), Sexpr.SList (_, [Sexpr.SAtom (_, "constant_body"), t, b])]) =>
        let val (params, ty) = readPair (readList readName, readType) t
        in TypedConstant {params = params, ty = ty, body = readOption readTerm b}
        end
    | Sexpr.SList (_, [Sexpr.SAtom (_, "InductiveDecl"), b]) => TypedInductive (readBlock readTypedBody b)
    | Sexpr.SList (_, [Sexpr.SAtom (_, "TypeAliasDecl"), a]) => Alias (readOption (readPair (readList readTypeVar, readType)) a)
    | _ => expected (e, "(ConstantDecl (constant_body TYPE BODY)), (InductiveDecl BLOCK) or (TypeAliasDecl ALIAS)")

  val readUntypedEnv = readList (readPair (readKername, readDecl))
  val readTypedEnv =
    readList (fn e =>
      let val ((name, deps), decl) = readPair (readPair (readKername, readBool), readTypedDecl) e
      in {name = name, deps = deps, decl = decl}
      end)

  fun parse text =
    let
      val e = Sexpr.parseSpannedWith config NONE (decimalEscapes text)
              handle Sexpr.ParseError (span, what) => fail (span, what)
    in
      case e of
        Sexpr.SList (_, [Sexpr.SAtom (_, "Untyped"), env, main]) => Untyped (readUntypedEnv env, readOption readTerm main)
      | Sexpr.SList (_, [Sexpr.SAtom (_, "Typed"), env, main]) => Typed (readTypedEnv env, readOption readTerm main)
      | _ => expected (e, "(Untyped ENV MAIN) or (Typed ENV MAIN)")
    end

  (* ---- Writing ---- *)

  fun print program =
    let
      val buf = CharBuf.new 4096
      fun put s = CharBuf.pushString (buf, s)

      (* A form: a word, and each of its parts after a blank. *)
      fun form (word, parts) = (put "("; put word; List.app (fn part => (put " "; part ())) parts; put ")")

      fun list write xs () =
        (put "(";
         case xs of
           [] => ()
         | x :: xs => (write x (); List.app (fn x => (put " "; write x ())) xs);
         put ")")

      fun pair (a, b) () = (put "("; a (); put " "; b (); put ")")

      fun option write x () =
        case x of
          NONE => put "None"
        | SOME x => form ("Some", [write x])

      fun number n () = Sexpr.pushInt (buf, n)
      fun integer n () = Sexpr.pushIntInf (buf, n)
      fun word (words, x) () = put (#1 (valOf (List.find (fn (_, y) => y = x) words)))
      fun bool b = word (truths, b)

      fun string s () =
        let
          fun char c =
            case c of
              #"\n" => "\\n"
            | #"\r" => "\\r"
            | #"\t" => "\\t"
            | #"\"" => "\\\""
            | #"\\" => "\\\\"
            | c =>
                if c >= #" " andalso c <> #"\127" then String.str c
                else "\\" ^ StringCvt.padLeft #"0" 3 (Int.toString (Char.ord c))
        in
          put "\""; put (String.translate char s); put "\""
        end

      fun modpath m () =
        case m of
          File d => form ("MPfile", [list string d])
        | Bound (d, id, n) => form ("MPbound", [list string d, string id, number n])
        | Dot (m, id) => form ("MPdot", [modpath m, string id])

      fun kername (m, id) = pair (modpath m, string id)
      fun inductive {block, index} () = form ("inductive", [kername block, number index])

      fun name x () =
        case x of
          NONE => put "nAnon"
        | SOME id => form ("nNamed", [string id])

      fun float w () =
        case partsOf w of
          NotANumber => put "S754_nan"
        | Zero s => form ("S754_zero", [bool s])
        | Infinity s => form ("S754_infinity", [bool s])
        | Finitely (s, m, e) => form ("S754_finite", [bool s, integer (Word64.toLargeInt m), number e])

      fun term t () =
        case t of
          Box => put "tBox"
        | Rel n => form ("tRel", [number n])
        | Named id => form ("tVar", [string id])
        | Evar (n, ts) => form ("tEvar", [number n, list term ts])
        | Lambda (x, t) => form ("tLambda", [name x, term t])
        | LetIn (x, v, t) => form ("tLetIn", [name x, term v, term t])
        | App (f, a) => form ("tApp", [term f, term a])
        | Const k => form ("tConst", [kername k])
        | Construct (i, n, ts) => form ("tConstruct", [inductive i, number n, list term ts])
        | Case {inductive = i, params, subject, branches} =>
            form ("tCase", [pair (inductive i, number params), term subject,
                            list (fn (xs, t) => pair (list name xs, term t)) branches])
        | Proj {inductive = i, params, field, subject} =>
            form ("tProj", [fn () => form ("projection", [inductive i, number params, number field]), term subject])
        | Fix (fs, n) => form ("tFix", [list function fs, number n])
        | CoFix (fs, n) => form ("tCoFix", [list function fs, number n])
        | Int n => primitive ("primInt", integer n)
        | Float w => primitive ("primFloat", float w)
        | String s => primitive ("primString", string s)
        | Array {default, elements} =>
            primitive ("primArray", fn () => form ("array_model", [term default, list term elements]))
        | Lazy t => form ("tLazy", [term t])
        | Force t => form ("tForce", [term t])
      and function {name = x, body, principal} () = form ("def", [name x, term body, number principal])
      and primitive (tag, value) = form ("tPrim", [fn () => form (tag, [value])])

      fun ty t () =
        case t of
          TBox => put "TBox"
        | TAny => put "TAny"
        | TArr (a, b) => form ("TArr", [ty a, ty b])
        | TApp (a, b) => form ("TApp", [ty a, ty b])
        | TVar n => form ("TVar", [number n])
        | TInd i => form ("TInd", [inductive i])
        | TConst k => form ("TConst", [kername k])

      fun typeVar {name = x, logical, arity, sort} () =
        form ("type_var_info", [name x, bool logical, bool arity, bool sort])

      fun body ({name = id, propositional, elimination, constructors, projections} : body) () =
        form ("one_inductive_body",
              [string id, bool propositional, word (eliminations, elimination),
               list (fn (id, n) => fn () => form ("constructor_body", [string id, number n])) constructors,
               list (fn id => fn () => form ("projection_body", [string id])) projections])

      fun typedBody ({name = id, propositional, elimination, params, constructors, projections} : typed_body) () =
        form ("one_inductive_body",
              [string id, bool propositional, word (eliminations, elimination), list typeVar params,
               list (fn {name = id, fields, arity} =>
                       pair (pair (string id, list (fn (x, t) => pair (name x, ty t)) fields), number arity))
                 constructors,
               list (fn (id, t) => pair (string id, ty t)) projections])

      fun block write {finite, params, bodies} () =
        form ("InductiveDecl",
              [fn () => form ("mutual_inductive_body", [word (recursivities, finite), number params, list write bodies])])

      fun constant parts () = form ("ConstantDecl", [fn () => form ("constant_body", parts)])

      fun decl d =
        case d of
          Constant t => constant [option term t]
        | Inductive b => block body b

      fun typedDecl d =
        case d of
          TypedConstant {params, ty = t, body} => constant [pair (list name params, ty t), option term body]
        | TypedInductive b => block typedBody b
        | Alias a => fn () => form ("TypeAliasDecl", [option (fn (vs, t) => pair (list typeVar vs, ty t)) a])
    in
      case program of
        Untyped (env, main) => form ("Untyped", [list (fn (k, d) => pair (kername k, decl d)) env, option term main])
      | Typed (env, main) =>
          form ("Typed", [list (fn {name, deps, decl = d} => pair (pair (kername name, bool deps), typedDecl d)) env, option term main]);
      CharBuf.toString buf
    end
end
