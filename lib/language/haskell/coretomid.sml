(* Core to Mid (coretomid_sig.sml): Mid's text written from Core, in
   A-normal form by continuations. An expression is translated with what is
   to be done with its value, a continuation, which knows the Core type it
   wants and whether it may be copied into each branch (a return or a jump)
   or needs a join point. A variable of Core is held in Mid as its value, a
   suspension of it, a cell holding the suspension (in a letrec), or nothing
   (the state token). *)
structure CoreToMid : CORE_TO_MID =
struct
  open Core

  datatype fault = ThunkInSlot | ForceBehindCast | SuspTypeArg

  (* whether Core to Mid holds what it writes to its rules, which rhc sets
     at lint level 2; and what a breach of one is *)
  val checking = ref false
  val selectorShapes = ref true
  exception Breach of string

  (* a type of Mid's text with susp at its head: a slot's, which no type
     argument is (D4: a type variable stands for a value; the lead's ruling
     of M28's last rule, which lives here, not in MidLint, since SML uses its
     polymorphic functions at T susp) *)
  fun isSuspType (t : string) : bool = String.isSuffix " susp" t orelse String.isSuffix " susp)" t

  exception Unsupported of string

  datatype abi = Function | Suspension | Literal
  datatype layout = Bare | Box | Clear

  (* ---- What is not lowered ---- *)

  (* a form of polymorphism Mid's types do not say, or Core to Mid does not
     yet: a function of a forall, a type after a value, a polymorphic value
     of a letrec or one that is no type lambda *)
  fun unlowered what = raise Unsupported (what ^ ": a form of polymorphism Core to Mid does not lower")

  (* ---- Bindings ---- *)

  datatype rep =
      Value of string      (* the value: a Mid atom *)
    | Lazy of string       (* a suspension of the value *)
    | Cell of string       (* a cell holding the suspension: a letrec's value, while the letrec is made *)
    | Erased               (* the state token *)
    | Partial of string * string list
                           (* a polymorphic function at its first types, the rest the binding's own *)

  (* a variable: how Mid holds it, its Core type, and how many type
     variables its Mid binding abstracts over *)
  type binding = {rep : rep, ty : ty, arity : int}

  type env = {vals : binding StringMap.map, tyvars : string StringMap.map}

  (* a newtype is erased, but one that reaches itself through newtypes,
     which System F cannot say (D2), is a box: a datatype of one
     constructor, whose field is the evaluated value it wraps *)
  (* a newtype erased (NewT), a box (BoxT), or a box made transparent
     (ClearT): its values its field's, through unsafe_cast alone *)
  datatype shape = DataT of (string * ty list) list | NewT of ty | BoxT of string * ty | ClearT of string * ty | Builtin
  type tycon = {name : string, params : (string * kind) list, shape : shape}

  (* ---- Mid's text, as it is made ---- *)

  (* Mid's text: its pieces in order, copied once, into one string, where
     the whole is flattened (`flatten`). The text of a binder is written
     around the text of its scope, which a match of N clauses nests N deep,
     and `^` would copy each level's inside again at every level around
     it: N^2 bytes (the big-adts roadmap's hand-over, site 1) *)
  datatype text = Str of string | Join of text list

  fun flatten (t : text) : string =
    let
      fun go ([], acc) = String.concat (List.rev acc)
        | go (Str s :: rest, acc) = go (rest, s :: acc)
        | go (Join ts :: rest, acc) = go (ts @ rest, acc)
    in go ([t], []) end

  (* the texts ts, sep between each and the next *)
  fun joinWith (sep : string) (ts : text list) : text =
    case ts of
      [] => Str ""
    | t :: rest => Join (t :: List.foldr (fn (u, acc) => Str sep :: u :: acc) [] rest)

  (* what is done with a value: the Core type it is wanted at, whether the
     continuation may be copied into each branch, and the Mid it makes of an
     atom of that type *)
  type cont = {dup : bool, tail : bool, want : ty, k : string -> text}

  fun member (x, xs) = List.exists (fn y => y = x) xs
  fun commas xs = String.concatWith ", " xs

  (* the type arguments of a use, each a value's type: at lint level 2 one
     with susp at its head is a breach (M10b) *)
  fun typeArgs (use : string, ts : string list) : string =
    (if !checking then
       case List.find isSuspType ts of
         SOME t => raise Breach ("a use of " ^ use ^ " is given the type argument " ^ t
                                 ^ ", a suspension's, where a type variable stands for a value (D4)")
       | NONE => ()
     else ();
     "[" ^ commas ts ^ "]")

  fun isWorld t = case stripEval t of TCon "World" => true | _ => false
  fun isUnlifted t = case stripEval t of TCon "World" => true | TUTuple _ => true | _ => false

  (* ---- Precise types, as CoreLint works them out ---- *)

  fun sub (a, e) =
    case (a, e) of
      (TEval a', TEval e') => equalTy (a', e')
    | (TEval a', _) => subInner (a', e)
    | (_, TEval _) => false
    | _ => subInner (a, e)
  and subInner (a, e) =
    case (a, e) of
      (TUTuple xs, TUTuple ys) => length xs = length ys andalso ListPair.all sub (xs, ys)
    | (TFun (p, r), TFun (q, s)) => equalTy (p, q) andalso subInner (r, s)
    | _ => equalTy (a, e)

  fun relax t =
    case t of
      TEval u => relax u
    | TUTuple ts => TUTuple (List.map relax ts)
    | TFun (p, r) => TFun (p, relax r)
    | _ => t

  (* ---- What every program's Mid has ---- *)

  (* the globals of the prelude that have an identity, the exceptions of
     Core: in a program of units one unit makes them, the runtime's, and
     each other one's text declares them as the prelude does, its client
     reading them as imports (M21) *)
  val shared = ["grtErrorCall", "grtIOError", "grtPatternMatchFail", "grtNonTermination"]

  (* the exceptions of Core, each with its message, and the functions of
     the primitives that are no primitive of Mid: an exception's kind, name
     and message, a code point's character, and its bytes in UTF-8. The
     VM's built-in Loop, which ENTER raises of a suspension under evaluation
     (docs/bytecode.md), is NonTermination, <<loop>> (ruling 58) *)
  val prelude = String.concatWith "\n"
    ["(datatype option ('a) (0 \"NONE\") (1 \"SOME\" : 'a))",
     "(val grtErrorCall : exncon (return (newexn \"ErrorCall\")))",
     "(val grtIOError : exncon (return (newexn \"IOError\")))",
     "(val grtPatternMatchFail : exncon (return (newexn \"PatternMatchFail\")))",
     "(val grtNonTermination : exncon (return (newexn \"NonTermination\")))",
     "(funs",
     "  (fn grtExnKind ((vrtE : exn)) : int \"exn_kind\"",
     "    (let (vrtC : exncon) (exncon vrtE)",
     "    (let (vrt0 : bool) (prim ptr_eq vrtC grtErrorCall : (exncon * exncon) -> bool)",
     "    (if vrt0 (return 0)",
     "    (let (vrt1 : bool) (prim ptr_eq vrtC grtIOError : (exncon * exncon) -> bool)",
     "    (if vrt1 (return 1)",
     "    (let (vrt2 : bool) (prim ptr_eq vrtC grtPatternMatchFail : (exncon * exncon) -> bool)",
     "    (if vrt2 (return 2)",
     "    (let (vrt3 : bool) (prim ptr_eq vrtC grtNonTermination : (exncon * exncon) -> bool)",
     "    (if vrt3 (return 3)",
     "    (let (vrtN : string) (prim exn_name vrtE : exn -> string)",
     "    (let (vrtL : bool) (prim poly_eq vrtN \"Loop\" : (string * string) -> bool)",
     "    (if vrtL (return 3)",
     "    (let (vrt4 : bool) (prim poly_eq vrtN \"Div\" : (string * string) -> bool)",
     "    (if vrt4 (return 4)",
     "    (let (vrt5 : bool) (prim poly_eq vrtN \"Overflow\" : (string * string) -> bool)",
     "    (if vrt5 (return 5)",
     "    (let (vrt6 : bool) (prim poly_eq vrtN \"Subscript\" : (string * string) -> bool)",
     "    (if vrt6 (return 6)",
     "    (let (vrt7 : bool) (prim poly_eq vrtN \"Chr\" : (string * string) -> bool)",
     "    (if vrt7 (return 7)",
     "    (let (vrt8 : bool) (prim poly_eq vrtN \"Domain\" : (string * string) -> bool)",
     "    (if vrt8 (return 8) (return ~1))))))))))))))))))))))))",
     "  (fn grtExnName ((vrnE : exn)) : string \"exn_name\"",
     "    (let (vrnK : int) (app grtExnKind vrnE)",
     "    (let (vrn0 : bool) (prim poly_eq vrnK 0 : (int * int) -> bool) (if vrn0 (return \"ErrorCall\")",
     "    (let (vrn1 : bool) (prim poly_eq vrnK 1 : (int * int) -> bool) (if vrn1 (return \"IOError\")",
     "    (let (vrn2 : bool) (prim poly_eq vrnK 2 : (int * int) -> bool) (if vrn2 (return \"PatternMatchFail\")",
     "    (let (vrn3 : bool) (prim poly_eq vrnK 3 : (int * int) -> bool) (if vrn3 (return \"NonTermination\")",
     "    (let (vrn4 : bool) (prim poly_eq vrnK 4 : (int * int) -> bool) (if vrn4 (return \"Div\")",
     "    (let (vrn5 : bool) (prim poly_eq vrnK 5 : (int * int) -> bool) (if vrn5 (return \"Overflow\")",
     "    (let (vrn6 : bool) (prim poly_eq vrnK 6 : (int * int) -> bool) (if vrn6 (return \"Subscript\")",
     "    (let (vrn7 : bool) (prim poly_eq vrnK 7 : (int * int) -> bool) (if vrn7 (return \"Chr\")",
     "    (let (vrn8 : bool) (prim poly_eq vrnK 8 : (int * int) -> bool) (if vrn8 (return \"Domain\")",
     "    (return (prim exn_name vrnE : exn -> string))))))))))))))))))))))",
     "  (fn grtExnMessage ((vrmE : exn)) : string \"exn_message\"",
     "    (let (vrmK : int) (app grtExnKind vrmE)",
     "    (let (vrmS : bool) (prim int_lt vrmK 3 : (int * int) -> bool)",
     "    (let (vrmP : bool) (prim int_ge vrmK 0 : (int * int) -> bool)",
     "    (let (vrm1 : bool) (prim poly_eq vrmK 1 : (int * int) -> bool)",
     "    (if vrm1 (let (vrmI : (string * int * string * int)) (exnarg vrmE : (string * int * string * int)) (return (select 0 vrmI)))",
     "    (if vrmS (if vrmP (return (exnarg vrmE : string)) (return \"\"))",
     "    (let (vrm3 : bool) (prim poly_eq vrmK 3 : (int * int) -> bool) (if vrm3 (return \"<<loop>>\")",
     "    (let (vrm4 : bool) (prim poly_eq vrmK 4 : (int * int) -> bool) (if vrm4 (return \"divide by zero\")",
     "    (let (vrm5 : bool) (prim poly_eq vrmK 5 : (int * int) -> bool) (if vrm5 (return \"arithmetic overflow\")",
     "    (let (vrm6 : bool) (prim poly_eq vrmK 6 : (int * int) -> bool) (if vrm6 (return \"index out of range\")",
     "    (let (vrm7 : bool) (prim poly_eq vrmK 7 : (int * int) -> bool) (if vrm7 (return \"chr\")",
     "    (let (vrm8 : bool) (prim poly_eq vrmK 8 : (int * int) -> bool) (if vrm8 (return \"domain\")",
     "    (return \"\"))))))))))))))))))))",
     "  (fn grtChr ((vrcC : int)) : int \"chr\"",
     "    (let (vrcL : bool) (prim int_lt vrcC 0 : (int * int) -> bool)",
     "    (let (vrcH : bool) (prim int_gt vrcC 1114111 : (int * int) -> bool)",
     "    (if vrcL (let (vrcK : exncon) (builtinexn 6) (let (vrcE : exn) (mkexn vrcK ()) (raise vrcE)))",
     "    (if vrcH (let (vrcK2 : exncon) (builtinexn 6) (let (vrcE2 : exn) (mkexn vrcK2 ()) (raise vrcE2)))",
     "    (return vrcC))))))",
     "  (fn grtByte ((vrbN : int)) : string \"byte\"",
     "    (let (vrbC : char) (prim int_to_char vrbN : int -> char)",
     "    (return (prim string_from_char vrbC : char -> string))))",
     "  (fn grtLow ((vrlC : int) (vrlD : int)) : string \"utf8_continuation\"",
     "    (let (vrlQ : int) (prim int_div vrlC vrlD : (int * int) -> int)",
     "    (let (vrlM : int) (prim int_mod vrlQ 64 : (int * int) -> int)",
     "    (let (vrlB : int) (prim int_add vrlM 128 : (int * int) -> int)",
     "    (return (app grtByte vrlB))))))",
     "  (fn grtUtf8 ((vruC : int)) : string \"utf8\"",
     "    (let (vru1 : bool) (prim int_lt vruC 128 : (int * int) -> bool)",
     "    (if vru1 (return (app grtByte vruC))",
     "    (let (vruL : string) (app grtLow vruC 1)",
     "    (let (vru2 : bool) (prim int_lt vruC 2048 : (int * int) -> bool)",
     "    (if vru2",
     "      (let (vruQ : int) (prim int_div vruC 64 : (int * int) -> int)",
     "      (let (vruH : int) (prim int_add vruQ 192 : (int * int) -> int)",
     "      (let (vruB : string) (app grtByte vruH)",
     "      (return (prim string_concat vruB vruL : (string * string) -> string)))))",
     "    (let (vruM : string) (app grtLow vruC 64)",
     "    (let (vru3 : bool) (prim int_lt vruC 65536 : (int * int) -> bool)",
     "    (if vru3",
     "      (let (vruQ3 : int) (prim int_div vruC 4096 : (int * int) -> int)",
     "      (let (vruH3 : int) (prim int_add vruQ3 224 : (int * int) -> int)",
     "      (let (vruB3 : string) (app grtByte vruH3)",
     "      (let (vruT3 : string) (prim string_concat vruB3 vruM : (string * string) -> string)",
     "      (return (prim string_concat vruT3 vruL : (string * string) -> string))))))",
     "    (let (vruN : string) (app grtLow vruC 4096)",
     "    (let (vruQ4 : int) (prim int_div vruC 262144 : (int * int) -> int)",
     "    (let (vruH4 : int) (prim int_add vruQ4 240 : (int * int) -> int)",
     "    (let (vruB4 : string) (app grtByte vruH4)",
     "    (let (vruT4 : string) (prim string_concat vruB4 vruN : (string * string) -> string)",
     "    (let (vruU4 : string) (prim string_concat vruT4 vruM : (string * string) -> string)",
     "    (return (prim string_concat vruU4 vruL : (string * string) -> string)))))))))))))))))",
     "  (fn grtRead ((vhH : int) (vhN : int)) : string \"read\"",
     "    (handle vhX (return (prim file_read_vec vhH vhN : (int * int) -> string))",
     "      (let (vhI : (string * int * string * int)) (tuple \"read failed\" 8 \"\" vhH)",
     "      (let (vhE : exn) (mkexn grtIOError vhI) (raise vhE)))))",
     "  (fn grtEndText ((vetE : exn)) : string \"end_text\"",
     "    (let (vetM : string) (app grtExnMessage vetE)",
     "    (let (vetK : int) (app grtExnKind vetE)",
     "    (let (vetI : bool) (prim poly_eq vetK 1 : (int * int) -> bool)",
     "    (if vetI",
     "      (let (vetC : int) (app grtIoCode vetE)",
     "      (let (vetU : bool) (prim poly_eq vetC 0 : (int * int) -> bool)",
     "      (if vetU",
     "        (let (vetA : string) (prim string_concat \"user error (\" vetM : (string * string) -> string)",
     "        (return (prim string_concat vetA \")\" : (string * string) -> string)))",
     "        (return vetM))))",
     "      (return vetM))))))",
     "  (fn grtIoCode ((vicE : exn)) : int \"exn_io_code\"",
     "    (let (vicK : int) (app grtExnKind vicE)",
     "    (let (vicB : bool) (prim poly_eq vicK 1 : (int * int) -> bool)",
     "    (if vicB (let (vicI : (string * int * string * int)) (exnarg vicE : (string * int * string * int)) (return (select 1 vicI))) (return 0)))))",
     "  (fn grtIoFile ((vifE : exn)) : string \"exn_io_file\"",
     "    (let (vifK : int) (app grtExnKind vifE)",
     "    (let (vifB : bool) (prim poly_eq vifK 1 : (int * int) -> bool)",
     "    (if vifB (let (vifI : (string * int * string * int)) (exnarg vifE : (string * int * string * int)) (return (select 2 vifI))) (return \"\")))))",
     "  (fn grtIoHandle ((vihE : exn)) : int \"exn_io_handle\"",
     "    (let (vihK : int) (app grtExnKind vihE)",
     "    (let (vihB : bool) (prim poly_eq vihK 1 : (int * int) -> bool)",
     "    (if vihB (let (vihI : (string * int * string * int)) (exnarg vihE : (string * int * string * int)) (return (select 3 vihI))) (return ~1)))))",
     "  (fn grtIsInfinite ((viX : real)) : bool \"is_infinite\"",
     "    (let (viN : bool) (prim real_is_nan viX : real -> bool)",
     "    (if viN (return (con0 0 : bool))",
     "      (let (viD : real) (prim real_sub viX viX : (real * real) -> real)",
     "      (return (prim real_is_nan viD : real -> bool))))))",
     "  (fn grtIsNegativeZero ((vzX : real)) : bool \"is_negative_zero\"",
     "    (let (vzZ : bool) (prim real_eq vzX 0.0 : (real * real) -> bool)",
     "    (if vzZ (return (prim real_sign_bit vzX : real -> bool)) (return (con0 0 : bool)))))",
     "  (fn grtIsDenormal ((vdX : real) (vdN : real)) : bool \"is_denormalized\"",
     "    (let (vdZ : bool) (prim real_eq vdX 0.0 : (real * real) -> bool)",
     "    (if vdZ (return (con0 0 : bool))",
     "      (let (vdA : real) (prim real_abs vdX : real -> real)",
     "      (return (prim real_lt vdA vdN : (real * real) -> bool))))))",
     "  (fn grtDecode ((vcX : real) (vcB : int)) : (int * int) \"decode\"",
     "    (let (vcZ : bool) (prim real_eq vcX 0.0 : (real * real) -> bool)",
     "    (if vcZ (return (tuple 0 0))",
     "      (let (vcM : real) (prim real_frexp_man vcX : real -> real)",
     "      (let (vcE : int) (prim real_frexp_exp vcX : real -> int)",
     "      (let (vcS : real) (prim real_ldexp vcM vcB : (real * int) -> real)",
     "      (let (vcI : int) (prim real_trunc vcS : real -> int)",
     "      (let (vcF : int) (prim int_sub vcE vcB : (int * int) -> int)",
     "      (return (tuple vcI vcF))))))))))",
     "  (fn grtOpen ((voP : string) (voM : int)) : int \"open\"",
     "    (let (voO : int option) (prim file_open voP voM : (string * int) -> int option)",
     "    (case voO (0 (return ~1)) (1 (return (decon 1 voO : int option)))))))\n"]

  (* a program compiled whole (imports NONE), or a unit, each import bound
     as its interface says *)
  fun compile ({fault : fault option, imports : (string * abi) list option, makesShared : bool,
                newtypes : (string * layout) list}, prog : program)
              : {text : string, names : (string * string) list, abi : (string * abi) list, boxed : (string * layout) list} =
    let
      (* a whole program has no import *)
      val () =
        case (imports, List.find (fn Import _ => true | _ => false) prog) of
          (NONE, SOME (Import (x, _))) => raise Unsupported ("an import of another unit, " ^ x ^ ", in a program compiled whole")
        | _ => ()
      (* ---- The declarations ---- *)
      val decls = builtinData @ prog
      val tycons : tycon StringMap.map ref = ref StringMap.empty
      (* the newtypes the field of newtype t names, through newtypes *)
      val newtypeFields = List.mapPartial (fn Newtype (t, _, _, f) => SOME (t, f) | _ => NONE) decls
      fun namesIn t =
        case t of
          TCon c => [c]
        | TVar _ => []
        | TApp (f, a) => namesIn f @ namesIn a
        | TFun (a, b) => namesIn a @ namesIn b
        | TForall (_, _, b) => namesIn b
        | TEval a => namesIn a
        | TUTuple ts => List.concat (List.map namesIn ts)
      fun recursiveNewtype t =
        let
          fun reach (seen, []) = false
            | reach (seen, n :: rest) =
                if n = t then true
                else if member (n, seen) then reach (seen, rest)
                else case List.find (fn (m, _) => m = n) newtypeFields of
                       SOME (_, f) => reach (n :: seen, namesIn f @ rest)
                     | NONE => reach (n :: seen, rest)
        in
          case List.find (fn (m, _) => m = t) newtypeFields of
            SOME (_, f) => reach ([], namesIn f)
          | NONE => false
        end
      (* the newtypes given fewer arguments than their parameters somewhere,
         a type constructor of their own, which Mid can name only where the
         newtype is a datatype (M28: `int state` where m is State Int) *)
      val partialNewtypes =
        let
          val arity = List.mapPartial (fn Newtype (t, ps, _, _) => SOME (t, length ps) | _ => NONE) decls
          fun ty (t, acc) =
            case t of
              TFun (a, b) => ty (a, ty (b, acc))
            | TForall (_, _, b) => ty (b, acc)
            | TEval a => ty (a, acc)
            | TUTuple ts => List.foldl ty acc ts
            | _ =>
                let
                  val (head, args) = spine t
                  val acc = case head of
                              TCon c => (case List.find (fn (n, _) => n = c) arity of
                                           SOME (_, k) => if length args < k andalso not (member (c, acc)) then c :: acc else acc
                                         | NONE => acc)
                            | _ => acc
                in List.foldl ty acc args end
          fun atom (_, acc) = acc
          fun exp (e, acc) =
            case e of
              Atom _ => acc
            | App (f, args) => List.foldl (fn (TyArg t, acc) => ty (t, acc) | (_, acc) => acc) (exp (f, acc)) args
            | Lam (bs, b) => List.foldl (fn (ValBinder (_, t), acc) => ty (t, acc) | (_, acc) => acc) (exp (b, acc)) bs
            | Let (_, t, r, b) => ty (t, exp (r, exp (b, acc)))
            | LetRec (bs, b) => List.foldl (fn ((_, t, r), acc) => ty (t, exp (r, acc))) (exp (b, acc)) bs
            | Case (sc, _, alts) =>
                List.foldl (fn (AltCon (_, _, r), acc) => exp (r, acc) | (AltConEx (_, _, _, r), acc) => exp (r, acc)
                             | (AltLit (_, r), acc) => exp (r, acc)
                             | (AltUTuple (_, r), acc) => exp (r, acc) | (AltDefault r, acc) => exp (r, acc))
                           (exp (sc, acc)) alts
            | Con (_, ts, _) => List.foldl ty acc ts
            | Prim (_, ts, _) => List.foldl ty acc ts
            | UTuple _ => acc
            | Cast (e, t) => ty (t, exp (e, acc))
        in
          List.foldl (fn (Data (_, _, cs), acc) => List.foldl (fn ((_, fs), acc) => List.foldl ty acc fs) acc cs
                       | (Newtype (_, _, _, f), acc) => ty (f, acc)
                       | (Val (_, t, e), acc) => ty (t, exp (e, acc))
                       | (Import (_, t), acc) => ty (t, acc))
                     [] decls
        end
      (* a newtype is a box where it reaches itself or is given fewer
         arguments than its parameters; one of another unit is as that unit
         made it, a fact of its interface (M21), and one it did not box is
         never given fewer here *)
      fun boxedNewtype t =
        case List.find (fn (n, _) => n = t) newtypes of
          SOME (_, l) => l <> Bare
        | NONE => recursiveNewtype t orelse member (t, partialNewtypes)
      val () =
        List.app (fn (t, Bare) => if member (t, partialNewtypes)
                                   then raise Unsupported ("the newtype " ^ t ^ " of another unit, which that unit does not box, "
                                                           ^ "given fewer arguments than its parameters")
                                   else ()
                   | _ => ())
                 newtypes
      val usedNames : string list ref = ref []
      fun midName c =
        let
          val clean = String.translate (fn ch => if Char.isAlphaNum ch orelse ch = #"_" then String.str ch else "_") c
          val base = if clean <> "" andalso Char.isUpper (String.sub (clean, 0)) then clean else "T" ^ clean
          fun try n = let val m = if n = 0 then base else base ^ "_" ^ Int.toString n
                      in if member (m, !usedNames) then try (n + 1) else (usedNames := m :: !usedNames; m) end
        in try 0 end
      val () =
        List.app (fn Data ("Bool", [], cons) => tycons := StringMap.insert (!tycons, "Bool", {name = "bool", params = [], shape = DataT cons})
                   | Data (t, ps, cons) => tycons := StringMap.insert (!tycons, t, {name = midName t, params = ps, shape = DataT cons})
                   | Newtype (t, ps, c, field) =>
                       tycons := StringMap.insert (!tycons, t, {name = if boxedNewtype t then midName t else t, params = ps,
                                                              shape = if not (boxedNewtype t) then NewT field
                                                                      else if List.exists (fn (n, l) => n = t andalso l = Clear) newtypes
                                                                      then ClearT (c, field)
                                                                      else BoxT (c, field)})
                   | Val _ => ()
                   | Import _ => ())
                 decls
      (* each constructor: its type, its tag, the types of its fields *)
      val cons : {tycon : string, tag : int, params : (string * kind) list, fields : ty list, count : int} StringMap.map =
        List.foldl (fn (Data (t, ps, cs), m) =>
                         let val count = length cs
                         in #2 (List.foldl (fn ((c, fs), (i, m)) =>
                                              (i + 1, StringMap.insert (m, c, {tycon = t, tag = i, params = ps, fields = fs, count = count})))
                                           (0, m) cs)
                         end
                     | (_, m) => m)
                   StringMap.empty decls
      fun conInfo c = case StringMap.find (cons, c) of SOME i => i | NONE => raise Fail ("CoreToMid: no constructor " ^ c)
      fun tyconInfo c = StringMap.find (!tycons, c)
      fun instFields (params : (string * kind) list, args, fields) =
        List.map (fn f => substTy (ListPair.map (fn ((a, _), t) => (a, t)) (params, args), f)) fields

      (* ---- A whole dictionary's cast (D37) ---- *)

      (* the newtype at t's head and t unfolded once: given its parameters,
         its field; given fewer, its field less the parameters it is not
         given, where the field ends in them and names them nowhere else,
         as CoreLint unfolds it *)
      fun unfoldOne t =
        case spine t of
          (TCon n, args) =>
            (case tyconInfo n of
               SOME {shape, params, ...} =>
                 let
                   val field = case shape of NewT f => SOME f | BoxT (_, f) => SOME f | ClearT (_, f) => SOME f | _ => NONE
                   val k = length args
                 in
                   case field of
                     NONE => NONE
                   | SOME f =>
                       if k = length params then SOME (n, hd (instFields (params, args, [f])))
                       else if k > length params then NONE
                       else
                         let
                           val missing = List.map #1 (List.drop (params, k))
                           val (h, fargs) = spine f
                           val j = length fargs - length missing
                           fun isVar (TVar a, b) = a = b
                             | isVar _ = false
                           fun names u = List.exists (fn a => member (a, missing)) (freeTyVars u)
                         in
                           if j >= 0 andalso ListPair.allEq isVar (List.drop (fargs, j), missing)
                              andalso not (List.exists names (h :: List.take (fargs, j)))
                           then SOME (n, substTy (ListPair.map (fn ((a, _), u) => (a, u)) (List.take (params, k), args),
                                                  apply (h, List.take (fargs, j))))
                           else NONE
                         end
                 end
             | NONE => NONE)
        | _ => NONE
      (* where a and b have one representation, equal where each newtype at
         a head that differs is unfolded (CoreLint's rule), the newtypes
         unfolded; NONE where they have not *)
      fun unfoldedBetween (a, b) =
        let
          fun go (a, b, fuel, acc) =
            if fuel = 0 then NONE
            else if equalTy (a, b) then SOME acc
            else
              let
                val ((ha, xs), (hb, ys)) = (spine a, spine b)
                val byArgs =
                  if equalTy (ha, hb) andalso length xs = length ys then
                    ListPair.foldl (fn (x, y, SOME acc) => go (x, y, fuel - 1, acc) | (_, _, NONE) => NONE) (SOME acc) (xs, ys)
                  else NONE
              in
                case byArgs of
                  SOME acc => SOME acc
                | NONE =>
                    case unfoldOne a of
                      SOME (n, a') => go (a', b, fuel - 1, n :: acc)
                    | NONE => (case unfoldOne b of SOME (n, b') => go (a, b', fuel - 1, n :: acc) | NONE => NONE)
              end
        in go (a, b, 50, []) end

      (* ---- Names ---- *)
      val counter = ref 0
      fun fresh prefix = (counter := !counter + 1; prefix ^ Int.toString (!counter))
      fun freshVar () = fresh "v"
      fun freshTyvar () = fresh "'t"
      fun quote s = "\"" ^ String.toString s ^ "\""

      (* ---- Types ---- *)

      (* SOME the number of the next variable of a forall, where the type
         being written names those in the order they are met: a text the
         same for two types that differ in those names alone (sameTy) *)
      val canonical : int option ref = ref NONE

      (* the Mid type of a value of t *)
      fun valTy (env : env) (t : ty) : string =
        case stripEval t of
          TVar a => (case StringMap.find (#tyvars env, a) of
                       SOME m => m
                     | NONE => raise Fail ("CoreToMid: the type variable " ^ a ^ " is not bound"))
        | TCon "Int" => "int"
        | TCon "Char" => "int"
        | TCon "Double" => "real"
        | TCon "Float" => "real"
        | TCon "Str" => "string"
        | TCon "Exn" => "exn"
        | TCon "World" => "unit"
        | TCon "Integer" => "IntInf.int"
        | TCon "Word" => "word"
        | TCon "Word64" => "Word64.word"
        | TFun (p, r) => "(" ^ slotTy env p ^ " -> " ^ valTy env r ^ ")"
        | TUTuple ts =>
            (case List.filter (not o isWorld) ts of
               [] => "unit"
             | [c] => slotTy env c
             | cs => "(" ^ String.concatWith " * " (List.map (slotTy env) cs) ^ ")")
        | TForall _ => let val (ms, env', body) = forallOf (env, t) in "(forall [" ^ ms ^ "] " ^ valTy env' body ^ ")" end
        | t =>
            case spine t of
              (* `->` given fewer than two types: Mid's lazy arrow as a type
                 name, `(~>)`, written after the types it is given as every
                 type name is, which given both is `a susp -> b`, as TFun's
                 is (rulings 60 and 65); its argument the value's type, the
                 name adding the suspension. Given both, the function type
                 itself. *)
              (TCon "->", []) => "(~>)"
            | (TCon "->", [a]) => "(" ^ valTy env a ^ ") (~>)"
            | (TCon "->", [a, r]) => valTy env (TFun (a, r))
            | (TCon "->", _) => raise Fail "CoreToMid: the function type's constructor given more than two types"
            | (TCon "Ref", [a]) => "(" ^ slotTy env a ^ " ref)"
            | (TCon "Arr", [a]) => "(" ^ slotTy env a ^ " array)"
            | (TCon c, args) =>
                (case tyconInfo c of
                   SOME {shape = NewT field, params, ...} => valTy env (hd (instFields (params, args, [field])))
                 | SOME {name, ...} =>
                     (case args of
                        [] => name
                      | [a] => "(" ^ valTy env a ^ ") " ^ name
                      | _ => "(" ^ commas (List.map (valTy env) args) ^ ") " ^ name)
                 | NONE => raise Fail ("CoreToMid: no type " ^ c))
            | (TVar m, args) =>
                (case args of
                   [a] => "(" ^ valTy env a ^ ") " ^ valTy env (TVar m)
                 | _ => "(" ^ commas (List.map (valTy env) args) ^ ") " ^ valTy env (TVar m))
            | _ => raise Fail ("CoreToMid: the type " ^ CoreText.showTy t)

      (* the variables a forall binds, named for Mid after their names in Core
         so that a type's text is one text, the environment that binds them,
         and the type under them; while canonical is SOME n, named in the
         order they are met instead, from n (sameTy) *)
      and forallOf (env : env, t : ty) : string * env * ty =
        let
          fun name a =
            case !canonical of
              SOME n => (canonical := SOME (n + 1); "'q#" ^ Int.toString n)
            | NONE => "'q" ^ String.translate (fn ch => if Char.isAlphaNum ch orelse ch = #"_" then String.str ch else "_") a
          fun go (TForall (a, _, b), env, ms) =
                let val m = name a
                in go (b, {vals = #vals env, tyvars = StringMap.insert (#tyvars env, a, m)}, m :: ms) end
            | go (b, env, ms) = (String.concatWith " " (List.rev ms), env, b)
        in go (stripEval t, env, []) end

      (* the Mid type of a slot of t: the value where t is evaluated or
         unlifted, a suspension of it where t is lazy; a lazy slot of a forall
         holds a suspension at every type, the forall outside *)
      and slotTy (env : env) (t : ty) : string =
        case t of
          TEval u => valTy env u
        | TForall _ => let val (ms, env', body) = forallOf (env, t) in "(forall [" ^ ms ^ "] " ^ slotTy env' body ^ ")" end
        | _ => if isUnlifted t then valTy env t else suspTy (valTy env t)

      (* the type of a suspension of a value of Mid type V, which may have a
         forall in it: a function of a polytype's argument held lazily, a
         rank-2 method in its dictionary among them (Mid is impredicative,
         D1 of the mid-proposals roadmap) *)
      and suspTy V = "(" ^ V ^ " susp)"

      (* whether a and b are of the same Mid type, written by write: the
         same text, or texts that differ in the names of their foralls'
         variables alone, which Mid takes as the same type (Ty.equal) *)
      fun sameTy (write : env -> ty -> string) (env : env, a : ty, b : ty) : bool =
        write env a = write env b
        orelse let
                 fun canon t = (canonical := SOME 0; write env t before canonical := NONE)
                               handle e => (canonical := NONE; raise e)
               in canon a = canon b end

      (* the type a let gives what a slot of t holds: a forall's a scheme,
         the variables it binds the let's own *)
      fun bindTy (env : env) (t : ty) : string =
        case t of
          TForall _ => let val (ms, env', body) = forallOf (env, t) in "[" ^ ms ^ "] " ^ slotTy env' body end
        | TEval (TForall _) => let val (ms, env', body) = forallOf (env, t) in "[" ^ ms ^ "] " ^ valTy env' body end
        | _ => slotTy env t

      (* ---- Suspensions, form C's (M9) ---- *)

      (* make the suspension of the code fun (of type unit -> V) *)
      fun makeSusp (V, code) = "(prim thunk_make " ^ code ^ " : (unit -> " ^ V ^ ") -> " ^ suspTy V ^ ")"
      fun forceSusp (V, s) =
        case fault of
          SOME ThunkInSlot => s
        | SOME ForceBehindCast => "(prim unsafe_cast " ^ s ^ " : (" ^ V ^ " susp) -> " ^ V ^ ")"
        | _ => "(prim thunk_force " ^ s ^ " : (" ^ V ^ " susp) -> " ^ V ^ ")"
      fun valueToSusp (V, a) = "(prim unsafe_cast " ^ a ^ " : " ^ V ^ " -> " ^ suspTy V ^ ")"
      (* the code of a suspension: what it does first, and with its value *)
      fun thunkEntry (body : text) : text =
        Join [Str ("(let (" ^ freshVar () ^ " : unit) (prim thunk_blackhole () : unit -> unit) "), body, Str ")"]
      fun thunkExit (V, a) : text =
        Str ("(let (" ^ freshVar () ^ " : unit) (prim thunk_self_update " ^ a ^ " : " ^ V ^ " -> unit) (return " ^ a ^ "))")

      (* ---- Mid helpers ---- *)

      fun letv (ty, rhs, body : string -> text) : text =
        let val v = freshVar () in Join [Str ("(let (" ^ v ^ " : " ^ ty ^ ") " ^ rhs ^ " "), body v, Str ")"] end

      (* the families of primitives a program names (CorePrimFamily), whose
         Mid text it has once *)
      val familiesUsed : string list ref = ref []

      (* Integer's literals, IntInf.int in Mid (M31, D20's D): each a global,
         made once, from an Int where it fits Mid's and otherwise from its
         sign and the bytes of its magnitude, the least significant first *)
      val integerLits : (IntInf.int * string) list ref = ref []
      fun integerGlobal i =
        case List.find (fn (j, _) => j = i) (!integerLits) of
          SOME (_, g) => g
        | NONE => let val g = fresh "gI" in integerLits := (i, g) :: !integerLits; g end
      fun integerDef (i, g) =
        let
          val bound = IntInf.pow (2, 62)
          fun bytes n = if n = 0 then [] else Char.chr (IntInf.toInt (IntInf.mod (n, 256))) :: bytes (IntInf.div (n, 256))
          val rhs =
            if IntInf.<= (IntInf.~ bound, i) andalso IntInf.< (i, bound) then
              "(prim intinf_from_int " ^ IntInf.toString i ^ " : int -> IntInf.int)"
            else
              "(prim intinf_make (con0 " ^ (if IntInf.< (i, 0) then "1" else "0") ^ " : bool) "
              ^ quote (String.implode (bytes (IntInf.abs i))) ^ " : (bool * string) -> IntInf.int)"
        in "(val " ^ g ^ " : IntInf.int (return " ^ rhs ^ "))\n" end

      (* A real as Mid's text, which Mid's reader takes as a real (a `.` or
         an `E`) and a VM's strtod reads back to it: a finite value as its
         17 digits, at most 24 characters; an infinity, which has no digits
         and which Real.fmt writes as `inf`, as 1E400, past the largest
         double, as the desugarer writes one (HsDesugarEnv.coreText) *)
      fun realText v =
        if Real.isFinite v then Real.fmt (StringCvt.SCI (SOME 16)) v
        else if Real.signBit v then "~1E400" else "1E400"
      (* A Double's literal is written as it is (the nearest double, as Core's
         interpreter reads it) where it is no longer than 24 characters, the
         most its value's text takes, and else as its value's text, so that
         no literal's digits pass what bytecode holds of a real's text (64
         characters, the VMs' loader); a Float's as its value, rounded to
         binary32 *)
      fun constText l =
        case l of
          LInt i => IntInf.toString i
        | LChar c => Int.toString c
        | LDouble s =>
            let val written = String.translate (fn #"-" => "~" | #"e" => "E" | #"+" => "" | c => String.str c) s
            in if size written <= 24 then written else realText (valOf (Real.fromString s)) end
        | LFloat s => realText (Real32.toLarge (valOf (Real32.fromString s)))
        | LStr s => quote s
        | LInteger i => integerGlobal i

      fun raiseBuiltin k = letv ("exncon", "(builtinexn " ^ Int.toString k ^ ")", fn c =>
                             letv ("exn", "(mkexn " ^ c ^ " ())", fn e => Str ("(raise " ^ e ^ ")")))

      (* ---- Environments ---- *)

      fun bindVal (env : env, x, b : binding) =
        if x = "_" then env else {vals = StringMap.insert (#vals env, x, b), tyvars = #tyvars env}
      fun bindTyvar (env : env, a, m) = {vals = #vals env, tyvars = StringMap.insert (#tyvars env, a, m)}
      fun lookup (env : env, x) =
        case StringMap.find (#vals env, x) of
          SOME b => b
        | NONE => raise Fail ("CoreToMid: the variable " ^ x ^ " is not bound")
      (* the binding of a value of type t in a slot of type t held as atom a *)
      fun slotBinding (t, a) : binding =
        let fun foralls (TForall (_, _, b)) = 1 + foralls b | foralls _ = 0
        in {rep = if isWorld t then Erased else if isEval t orelse isUnlifted t then Value a else Lazy a, ty = t,
            arity = foralls (stripEval t)} end

      (* ---- The type of an expression, as CoreLint has it ---- *)

      fun litTy' l = TEval (litTy l)
      fun applyTy (f, args) =
        List.foldl (fn (TyArg t, f) => (case stripEval f of
                                          TForall (a, _, b) => substTy ([(a, t)], b)
                                        | _ => raise Fail "CoreToMid: a type argument to no forall")
                     | (ValArg _, f) => (case stripEval f of TFun (_, r) => r | _ => raise Fail "CoreToMid: no function"))
                   f args
      fun typeOf (env : env) (e : exp) : ty =
        case e of
          Atom (Var x) => #ty (lookup (env, x))
        | Atom (Lit l) => litTy' l
        | App (f, args) => applyTy (typeOf env f, args)
        | Lam (bs, body) =>
            let val env' = List.foldl (fn (TyBinder (a, _), env) => bindTyvar (env, a, "'?")
                                        | (ValBinder (x, t), env) => bindVal (env, x, {rep = Erased, ty = t, arity = 0}))
                                      env bs
            in lamTy (bs, stripEval (typeOf env' body)) end
        | Let (x, t, _, body) => stripEval (typeOf (bindVal (env, x, {rep = Erased, ty = t, arity = 0})) body)
        | LetRec (bs, body) =>
            stripEval (typeOf (List.foldl (fn ((x, t, _), env) => bindVal (env, x, {rep = Erased, ty = t, arity = 0})) env bs) body)
        | Case (scrut, b, alts) =>
            let
              val st = stripEval (typeOf env scrut)
              val env' = bindVal (env, b, {rep = Erased, ty = if isUnlifted st then st else TEval st, arity = 0})
              fun altTy (AltCon (c, xs, rhs)) =
                    let
                      val {params, fields, ...} = conInfo c
                      val args = #2 (spine st)
                      val fs = instFields (params, args, fields)
                    in typeOf (ListPair.foldl (fn (x, f, env) => bindVal (env, x, {rep = Erased, ty = f, arity = 0})) env' (xs, fs)) rhs end
                | altTy (AltConEx (c, ts, xs, rhs)) =
                    (* M25: the hidden types bound, Mid's any (the erased type) *)
                    let
                      val {params, fields, ...} = conInfo c
                      val args = #2 (spine st)
                      val fs = instFields (params @ existentials (params, fields), args @ List.map TVar ts, fields)
                      val envT = List.foldl (fn (a, env) => bindTyvar (env, a, "any")) env' ts
                    in typeOf (ListPair.foldl (fn (x, f, env) => bindVal (env, x, {rep = Erased, ty = f, arity = 0})) envT (xs, fs)) rhs end
                | altTy (AltUTuple (xs, rhs)) =
                    (case st of
                       TUTuple ts => typeOf (ListPair.foldl (fn (x, t, env) => bindVal (env, x, {rep = Erased, ty = t, arity = 0})) env' (xs, ts)) rhs
                     | _ => raise Fail "CoreToMid: an unboxed tuple's alternative")
                | altTy (AltLit (_, rhs)) = typeOf env' rhs
                | altTy (AltDefault rhs) = typeOf env' rhs
              val ts = List.map altTy alts
            in
              case ts of
                t :: rest => if List.all (fn u => sub (u, t)) rest then stripEval t else relax t
              | [] => raise Fail "CoreToMid: a case with no alternative"
            end
        | Con (c, tys, _) => apply (TCon (#tycon (conInfo c)), List.take (tys, length (#params (conInfo c))))
        | Prim (p, tys, atoms) =>
            (case CorePrim.find p of
               SOME {ty, ...} => applyTy (ty, List.map TyArg tys @ List.map ValArg atoms)
             | NONE => raise Fail ("CoreToMid: no primitive " ^ p))
        | UTuple atoms => TUTuple (List.map (fn Var x => #ty (lookup (env, x)) | Lit l => litTy' l) atoms)
        | Cast (_, t) => t

      (* ---- Atoms ---- *)

      (* the suspension a cell holds *)
      fun readCell (env, t, c, k) = letv (slotTy env (stripEval t), "(prim ref_get " ^ c ^ " : (" ^ slotTy env (stripEval t) ^ " ref) -> "
                                                                   ^ slotTy env (stripEval t) ^ ")", k)

      (* the value of atom a, evaluated, and its Core type *)
      fun atomValue (env : env, a : atom, k : string * ty -> text) : text =
        case a of
          Lit l => k (constText l, litTy' l)
        | Var x =>
            let val {rep, ty, arity} = lookup (env, x)
                val () = if arity > 0 then unlowered ("the polymorphic " ^ x ^ " used at no type") else ()
                val V = valTy env ty
            in
              case rep of
                Value v => k (v, ty)
              | Lazy s => letv (V, forceSusp (V, s), fn v => k (v, stripEval ty))
              | Cell c => readCell (env, ty, c, fn s => letv (V, forceSusp (V, s), fn v => k (v, stripEval ty)))
              | Erased => k ("()", ty)
              | Partial _ => unlowered ("the polymorphic " ^ x ^ " used at no type")
            end

      (* atom a in a slot of type p: its value where p is evaluated or
         unlifted, a suspension where p is lazy *)
      fun atomSlot (env : env, a : atom, p : ty, k : string -> text) : text =
        if isWorld p then k "()"
        else if (case (a, stripEval p) of (Var _, TForall _) => true | _ => false) then
          polySlot (env, case a of Var x => x | _ => "", p, k)
        else if isEval p orelse isUnlifted p then atomValue (env, a, fn (v, _) => k v)
        else
          let val V = valTy env p
          in
            case a of
              Lit l => letv (slotTy env p, valueToSusp (V, constText l), k)
            | Var x =>
                let val {rep, ty, arity} = lookup (env, x)
                    val () = if arity > 0 then unlowered ("the polymorphic " ^ x ^ " given as a value") else ()
                in
                  case rep of
                    Lazy s => k s
                  | Value v => letv (slotTy env p, valueToSusp (V, v), k)
                  | Cell c => readCell (env, ty, c, k)
                  | Erased => k "()"
                  | Partial _ => unlowered ("the polymorphic " ^ x ^ " given as a value")
                end
          end

      (* the polymorphic x in a slot of a forall: as it is where it is held
         as the slot holds it, and otherwise a suspension at every type of
         the slot's variables *)
      and polySlot (env : env, x : string, p : ty, k : string -> text) : text =
        let
          val {rep, arity, ...} = lookup (env, x)
          val (ms, env', body) = forallOf (env, p)
          val vars = String.tokens Char.isSpace ms
          fun at (v, pre) = v ^ typeArgs (x, pre @ vars)
          fun suspended inst =
            let val V = valTy env' body
            in letv ("[" ^ ms ^ "] (" ^ V ^ " susp)", valueToSusp (V, inst), k) end
        in
          if arity <> length vars then raise Unsupported ("the polymorphic " ^ x ^ " in a slot of another number of types")
          else
            case (isEval p, rep) of
              (true, Value v) => k v
            | (false, Lazy s) => k s
            | (false, Value v) => suspended (at (v, []))
            | (false, Partial (v, pre)) => suspended (at (v, pre))
            | _ => raise Unsupported ("the polymorphic " ^ x ^ " in a strict slot of " ^ CoreText.showTy p)
        end

      fun atomSlots (env, atoms, ps, k : string list -> text) : text =
        let
          fun go ([], [], acc) = k (List.rev acc)
            | go (a :: rest, p :: ps, acc) = atomSlot (env, a, p, fn s => go (rest, ps, s :: acc))
            | go _ = raise Fail "CoreToMid: atoms and their slots differ in number"
        in go (atoms, ps, []) end

      (* ---- Continuations ---- *)

      (* a continuation that returns what it is given, as it is (tail): a
         call given to it is a tail call, `(return (app ...))`, which Mid
         makes a tail call at every level, -O0 among them *)
      fun returning t : cont = {dup = true, tail = true, want = stripEval t, k = fn a => Str ("(return " ^ a ^ ")")}

      (* a value of type from, where the continuation wants its type: an
         evaluated component of an unboxed tuple cast into its lazy slot *)
      fun deliver (env : env, c : cont, a : string, from : ty) : text =
        let val to = #want c
        in
          if sameTy valTy (env, from, to) then #k c a
          else
            case (stripEval from, stripEval to) of
              (TUTuple fs, TUTuple ts) =>
                let
                  val pairs = List.filter (fn (f, _) => not (isWorld f)) (ListPair.zip (fs, ts))
                  fun comp (i, (f, t), k) =
                    let
                      fun conv x = if sameTy slotTy (env, f, t) then k x
                                   else letv (slotTy env t, valueToSusp (valTy env t, x), k)
                    in
                      if length pairs = 1 then conv a
                      else letv (slotTy env f, "(select " ^ Int.toString i ^ " " ^ a ^ ")", conv)
                    end
                  fun go (_, [], acc) =
                        (case List.rev acc of
                           [x] => #k c x
                         | xs => letv (valTy env to, "(tuple " ^ String.concatWith " " xs ^ ")", #k c))
                    | go (i, p :: rest, acc) = comp (i, p, fn x => go (i + 1, rest, x :: acc))
                in go (0, pairs, []) end
            | (TFun (p, r), TFun (_, r')) =>
                (* a function whose result is more evaluated than wanted, as
                   CoreLint lets it be: a function around it *)
                let
                  val w = freshVar ()
                  val x = freshVar ()
                  val body = letv (valTy env r, "(app " ^ a ^ " " ^ x ^ ")",
                                   fn y => deliver (env, returning r', y, r))
                in
                  Join [Str ("(fun (fn " ^ w ^ " ((" ^ x ^ " : " ^ slotTy env p ^ ")) : " ^ valTy env r' ^ " \"fn\" "), body,
                        Str ") ", #k c w, Str ")"]
                end
            | _ => raise Fail ("CoreToMid: a value of " ^ valTy env from ^ " where " ^ valTy env to ^ " is wanted")
        end

      (* the polymorphic x, of a forall's type, used whole where the
         continuation wants a forall of as many variables: an erased
         newtype's constructor given its field, or its selector (Mid is
         impredicative, D1 of the mid-proposals roadmap). Its value where x
         is one; where x is lazy, a suspension at every type, as
         polyResult's: the code of a local function of unit that abstracts
         the forall's variables and forces x at them, called under a Let at
         a scheme of variables of its own, whose variable is the value.
         NONE where x is held otherwise. *)
      fun polyValue (env : env, x : string, c : cont) : text option =
        let
          val {rep, ty, ...} = lookup (env, x)
          fun peel (TForall (a, _, w), env, tvs) = let val m = freshTyvar () in peel (stripEval w, bindTyvar (env, a, m), m :: tvs) end
            | peel (w, env, tvs) = (env, w, List.rev tvs)
          fun scheme tvs = "[" ^ String.concatWith " " tvs ^ "]"
        in
          case rep of
            Value v => SOME (deliver (env, c, v, ty))
          | Lazy s =>
              let
                val (envC, wantC, tvsC) = peel (stripEval ty, env, [])
                val (envL, wantL, tvsL) = peel (stripEval ty, env, [])
                val V = valTy envC wantC
                val code = freshVar ()
                val v = freshVar ()
              in
                SOME (Join [Str ("(fun (fn " ^ code ^ " " ^ scheme tvsC ^ " ((" ^ freshVar () ^ " : unit)) : " ^ V ^ " "
                                 ^ quote x ^ " "),
                            letv (V, forceSusp (V, s ^ typeArgs (s, tvsC)), fn a => Str ("(return " ^ a ^ ")")),
                            Str (") (let (" ^ v ^ " : " ^ scheme tvsL ^ " " ^ valTy envL wantL ^ ") (app " ^ code
                                 ^ typeArgs (code, tvsL) ^ " ()) "),
                            deliver (env, c, v, ty), Str "))"])
              end
          | _ => NONE
        end

      (* f, given a continuation it may copy into each branch *)
      fun branching (env : env, c : cont, f : cont -> text) : text =
        if #dup c then f c
        else
          let
            val j = fresh "j"
            val v = freshVar ()
          in
            Join [Str ("(join " ^ j ^ " ((" ^ v ^ " : " ^ valTy env (#want c) ^ ")) "), #k c v, Str " ",
                  f {dup = true, tail = false, want = #want c, k = fn a => Str ("(jump " ^ j ^ " " ^ a ^ ")")}, Str ")"]
          end

      (* ---- Selectors by their shape (the roadmap's D17, C) ---- *)

      (* f of each expression of e, e's own first *)
      fun walk (f : exp -> unit) (e : exp) : unit =
        (f e;
         case e of
           App (g, _) => walk f g
         | Lam (_, b) => walk f b
         | Let (_, _, r, b) => (walk f r; walk f b)
         | LetRec (bs, b) => (List.app (fn (_, _, r) => walk f r) bs; walk f b)
         | Case (s, _, alts) =>
             (walk f s;
              List.app (fn AltCon (_, _, r) => walk f r | AltConEx (_, _, _, r) => walk f r | AltLit (_, r) => walk f r
                         | AltUTuple (_, r) => walk f r | AltDefault r => walk f r) alts)
         | Cast (b, _) => walk f b
         | _ => ())
      (* the variables an expression names itself, not those under it *)
      fun namedBy (e : exp) : string list =
        let fun vars atoms = List.mapPartial (fn Var x => SOME x | Lit _ => NONE) atoms
        in
          case e of
            Atom a => vars [a]
          | App (_, args) => vars (List.mapPartial (fn ValArg a => SOME a | TyArg _ => NONE) args)
          | Con (_, _, atoms) => vars atoms
          | Prim (_, _, atoms) => vars atoms
          | UTuple atoms => vars atoms
          | _ => []
        end
      (* how many times each variable is named in e *)
      fun occurrences (e : exp) : int StringMap.map =
        let
          val m = ref StringMap.empty
          fun note x = m := StringMap.insert (!m, x, 1 + getOpt (StringMap.find (!m, x), 0))
        in walk (fn e => List.app note (namedBy e)) e; !m end
      (* the names e names, a set *)
      fun namesOf (e : exp, s : unit StringMap.map) : unit StringMap.map =
        let val m = ref s
        in walk (fn e => List.app (fn x => m := StringMap.insert (!m, x, ())) (namedBy e)) e; !m end
      (* the globals of the program *)
      val globalNames =
        List.foldl (fn (Val (x, _, _), m) => StringMap.insert (m, x, ()) | (Import (x, _), m) => StringMap.insert (m, x, ())
                     | (_, m) => m) StringMap.empty prog
      fun isGlobal x = StringMap.member (globalNames, x)
      (* how many times the program names each global, worked out once, where
         a CAF has a selector's shape *)
      val globalCountsMade : int StringMap.map option ref = ref NONE
      fun globalCount x =
        let
          val counts =
            case !globalCountsMade of
              SOME m => m
            | NONE =>
                let
                  val m = ref StringMap.empty
                  fun note x = if isGlobal x then m := StringMap.insert (!m, x, 1 + getOpt (StringMap.find (!m, x), 0)) else ()
                in
                  List.app (fn Val (_, _, e) => walk (fn e => List.app note (namedBy e)) e | _ => ()) prog;
                  globalCountsMade := SOME (!m);
                  !m
                end
        in getOpt (StringMap.find (counts, x), 0) end
      (* the constructor k the one constructor of a data type, which is no
         class's dictionary (the desugaring's `%dict:`): a dictionary is
         small and lives as long as the program, so a selector of one keeps
         nothing alive that the collector could let go *)
      fun onlyConstructor k =
        case StringMap.find (cons, k) of
          SOME {count = 1, tycon, ...} =>
            not (String.isPrefix "%dict:" k)
            andalso (case tyconInfo tycon of SOME {shape = DataT [_], ...} => true | _ => false)
        | _ => false
      (* `case p of K x1 ... xn -> xi`, where K is the one constructor of its
         data type, maybe after lets the rest does not name (a failed
         match's): SOME (p, i). The case is found first, under the lets, and
         only then each let's name looked for in what follows it, the names
         of the rest gathered once from the inside out *)
      fun projection (e : exp) : (string * int) option =
        let
          fun lets (Let (y, _, r, body), acc) = lets (body, (y, r) :: acc)
            | lets (e, acc) = (e, acc)
          val (inner, ls) = lets (e, [])
          val found =
            case inner of
              Case (Atom (Var p), b, AltCon (k, xs, Atom (Var x)) :: rest) =>
                let
                  fun index (_, []) = NONE
                    | index (i, y :: ys) = if y = x then SOME i else index (i + 1, ys)
                in
                  if (case rest of [] => true | [AltDefault _] => true | _ => false) andalso onlyConstructor k
                     andalso x <> "_" andalso x <> b andalso p <> b
                  then Option.map (fn i => (p, i)) (index (0, xs))
                  else NONE
                end
            | _ => NONE
          (* the lets, innermost first, each against the names after it *)
          fun unnamed ([], _) = true
            | unnamed ((y, r) :: rest, names) =
                not (StringMap.member (names, y)) andalso unnamed (rest, namesOf (r, names))
        in
          case (found, ls) of
            (NONE, _) => NONE
          | (_, []) => found
          | (_, _) => if unnamed (ls, namesOf (inner, StringMap.empty)) then found else NONE
        end
      (* the functions of the program that give a field of their argument,
         as `fst` and a record's field do: each with the field's index *)
      val fieldFunctions : int StringMap.map =
        List.foldl (fn (Val (f, _, Lam (bs, body)), m) =>
                         (case List.filter (fn ValBinder _ => true | TyBinder _ => false) bs of
                            [ValBinder (r, _)] =>
                              (case (List.last bs, projection body) of
                                 (ValBinder _, SOME (p, i)) => if p = r then StringMap.insert (m, f, i) else m
                               | _ => m)
                          | _ => m)
                     | (_, m) => m)
                   StringMap.empty prog
      (* of the value of the top level being made: how many times it names
         each variable, the variables its lets bind to a suspension, and
         those the desugaring marked selectors (sel_mark) *)
      type facts = {counts : int StringMap.map, suspended : unit StringMap.map, marked : unit StringMap.map}
      fun factsOf (e : exp) : facts =
        let
          val suspended = ref StringMap.empty
          val marked = ref StringMap.empty
          fun note e =
            case e of
              Let (x, _, r, _) =>
                (case r of
                   Atom _ => ()
                 | Con _ => ()
                 | Cast _ => ()
                 | Lam (bs, _) => if List.exists (fn ValBinder _ => true | TyBinder _ => false) bs then ()
                                  else suspended := StringMap.insert (!suspended, x, ())
                 | _ => suspended := StringMap.insert (!suspended, x, ()))
            | Prim ("sel_mark", _, Var x :: _) => marked := StringMap.insert (!marked, x, ())
            | _ => ()
        in walk note e; {counts = occurrences e, suspended = !suspended, marked = !marked} end
      (* the value of the top level being made, and its facts once worked
         out, where a suspension of it has a selector's shape *)
      val current : (exp * facts option) ref = ref (Atom (Lit (LInt (IntInf.fromInt 0))), NONE)
      fun factsNow () =
        case !current of
          (_, SOME f) => f
        | (e, NONE) => let val f = factsOf e in current := (e, SOME f); f end
      (* the Mid names of the globals, once they are named (the program's
         genv): a local a let makes another name of one is held as the
         global is *)
      val globalMid : unit StringMap.map ref = ref StringMap.empty
      (* the field of a variable the code of a suspension of e takes, a
         selector by its shape, as GHC's are: a projection, or a field
         function applied to the variable; SOME (p, i) *)
      fun selected (e : exp) : (string * int) option =
        case projection e of
          SOME r => SOME r
        | NONE =>
            case e of
              App (Atom (Var f), args as _ :: _) =>
                (case (StringMap.find (fieldFunctions, f), List.filter (fn ValArg _ => true | TyArg _ => false) args, List.last args) of
                   (SOME i, [ValArg (Var p)], ValArg _) => SOME (p, i)
                 | _ => NONE)
            | _ => NONE

      (* ---- Expressions ---- *)

      fun exp (env : env, e : exp, c : cont) : text =
        case e of
          Atom (a as Var x) =>
            let
              fun foralls (TForall (_, _, b)) = 1 + foralls (stripEval b) | foralls _ = 0
              val arity = #arity (lookup (env, x))
              val whole = if arity > 0 andalso arity = foralls (stripEval (#want c)) then polyValue (env, x, c) else NONE
            in
              case whole of
                SOME t => t
              | NONE => atomValue (env, a, fn (v, t) => deliver (env, c, v, t))
            end
        | Atom a => atomValue (env, a, fn (v, t) => deliver (env, c, v, t))
        | App (f, args) => app (env, f, args, c)
        | Lam (bs, body) =>
            let val (def, name) = fundef (env, NONE, "fn", bs, body, #want c)
            in Join [Str "(fun ", def, Str " ", deliver (env, c, name, #want c), Str ")"] end
        | Let (x, t, rhs, body) => bind (env, x, t, rhs, fn env' => exp (env', body, c))
        | LetRec (bs, body) => bindRec (env, bs, fn env' => exp (env', body, c))
        | Case (scrut, b, alts) => caseOf (env, scrut, b, alts, c)
        | Con (k, tys, atoms) => con (env, k, tys, atoms, fn (a, t) => deliver (env, c, a, t))
        | Prim (p, tys, atoms) => prim (env, p, tys, atoms, c)
        | UTuple atoms =>
            (case #want c of
               TUTuple ws =>
                 let val kept = List.filter (fn (_, w) => not (isWorld w)) (ListPair.zip (atoms, ws))
                 in
                   atomSlots (env, List.map #1 kept, List.map #2 kept,
                              fn [] => #k c "()"
                               | [x] => #k c x
                               | xs => letv (valTy env (#want c), "(tuple " ^ String.concatWith " " xs ^ ")", #k c))
                 end
             | _ => raise Fail "CoreToMid: an unboxed tuple where none is wanted")
        | Cast (e, t) =>
            (* into or out of the newtype at a head, as CoreLint's rule
               reads it: into the one at t's head where its field is the
               value's type, out of the one at the value's where its field is
               t. A box is made or taken apart; an erased one is nothing; a
               transparent one, whose values are its field's, is an
               unsafe_cast between the two, evaluated. Both ways at once is
               a cycle of newtypes, whose one value is bottom, so no value
               reaches the cast: retyped alone. Else a whole dictionary's,
               to its class at a type of its representation (D37), through
               erased and transparent newtypes alone: an unsafe_cast. *)
            let
              (* SOME how the newtype at a's head is laid out, and its
                 field, where a's arguments are its parameters *)
              fun fieldOf a =
                case spine a of
                  (TCon n, args) =>
                    (case tyconInfo n of
                       SOME {shape, params, ...} =>
                         let
                           val (layout, field) = case shape of NewT f => (Bare, SOME f) | BoxT (_, f) => (Box, SOME f)
                                                             | ClearT (_, f) => (Clear, SOME f) | _ => (Bare, NONE)
                         in
                           case field of
                             SOME f => if length params = length args then SOME (layout, hd (instFields (params, args, [f])))
                                       else NONE
                           | NONE => NONE
                         end
                     | NONE => NONE)
                | _ => NONE
              (* SOME how the newtype at a's head is laid out, where it has
                 the field b *)
              fun unfoldsTo (a, b) =
                case fieldOf a of
                  SOME (layout, f) => if equalTy (f, b) then SOME layout else NONE
                | NONE => NONE
              (* the value's type; into a newtype whose field it is more
                 evaluated than, as CoreLint lets it be (a strict worker's
                 result under IO's cast), the field's, which the value is
                 delivered as first *)
              val from =
                let val v = stripEval (typeOf env e)
                in
                  case (unfoldsTo (t, v), unfoldsTo (v, t), fieldOf t) of
                    (NONE, NONE, SOME (_, f)) => if sub (v, f) then f else v
                  | _ => v
                end
              fun same () = exp (env, e, {dup = #dup c, tail = #tail c, want = from, k = #k c})
              fun unsafeCast () =
                if valTy env from = valTy env t then same ()
                else
                  exp (env, e, {dup = false, tail = false, want = from,
                                k = fn v => letv (valTy env t, "(prim unsafe_cast " ^ v ^ " : (" ^ valTy env from ^ ") -> ("
                                                                ^ valTy env t ^ "))", fn u => deliver (env, c, u, t))})
              fun transparent n = case tyconInfo n of SOME {shape = BoxT _, ...} => false | _ => true
            in
              case (unfoldsTo (t, from), unfoldsTo (from, t)) of
                (SOME Box, NONE) =>
                  (* into a box: the value, boxed *)
                  exp (env, e, {dup = false, tail = false, want = from,
                                k = fn v => letv (valTy env t, "(con 0 " ^ v ^ " : " ^ valTy env t ^ ")", fn b => deliver (env, c, b, t))})
              | (NONE, SOME Box) =>
                  exp (env, e, {dup = false, tail = false, want = from,
                                k = fn v => letv (valTy env t, "(decon 0 " ^ v ^ " : " ^ valTy env from ^ ")", fn u => deliver (env, c, u, t))})
              | (SOME Bare, NONE) => same ()
              | (NONE, SOME Bare) => same ()
              | (SOME Clear, NONE) => unsafeCast ()
              | (NONE, SOME Clear) => unsafeCast ()
              | (SOME _, SOME _) => unsafeCast ()
              | (NONE, NONE) =>
                  case (spine from, spine t, unfoldedBetween (from, t)) of
                    ((TCon a, _), (TCon b, _), SOME ns) =>
                      if a = b andalso (case tyconInfo a of SOME {shape = DataT _, ...} => true | _ => false)
                         andalso List.all transparent ns
                      then unsafeCast ()
                      else raise Fail ("CoreToMid: a cast from " ^ CoreText.showTy from ^ " to " ^ CoreText.showTy t
                                       ^ " through a box")
                  | _ => raise Fail ("CoreToMid: a cast from " ^ CoreText.showTy from ^ " to " ^ CoreText.showTy t
                                     ^ " unfolds no newtype at its head")
            end

      (* a function applied: its type arguments to its binding, its value
         arguments one at a time, each in its parameter's slot *)
      and app (env, f, args, c) =
        let
          fun tyArgs (TyArg t :: rest, acc) = tyArgs (rest, t :: acc)
            | tyArgs (rest, acc) = (List.rev acc, rest)
          val (tys, vals) = tyArgs (args, [])
          (* the value arguments, one at a time; type arguments after one
             (RankNTypes, the haskell2010 roadmap's M26: a function whose
             result is a polytype) at the value it gives, a variable of a
             polytype's type, as a polymorphic parameter is *)
          fun applyArgs (fv, fty, [], c) = deliver (env, c, fv, fty)
            | applyArgs (fv, fty, args as TyArg _ :: _, c) =
                (case stripEval fty of
                   TForall _ =>
                     let val (ts, rest) = tyArgs (args, [])
                     in applyArgs (fv ^ typeArgs (fv, List.map (valTy env) ts), applyTy (stripEval fty, List.map TyArg ts), rest, c) end
                 | t => raise Fail ("CoreToMid: " ^ CoreText.showTy t ^ " given a type"))
            | applyArgs (fv, fty, ValArg a :: rest, c) =
                (case stripEval fty of
                   TFun (p, r) =>
                     atomSlot (env, a, p, fn av =>
                       if null rest andalso #tail c andalso valTy env r = valTy env (#want c)
                       then Str ("(return (app " ^ fv ^ " " ^ av ^ "))")
                       else letv (valTy env r, "(app " ^ fv ^ " " ^ av ^ ")", fn rv => applyArgs (rv, r, rest, c)))
                 | TForall _ => unlowered "a function polymorphic in a type before a value argument"
                 | t => raise Fail ("CoreToMid: " ^ CoreText.showTy t ^ " applied"))
        in
          case f of
            Atom (Var x) =>
              let val {rep, ty, arity} = lookup (env, x)
              in
                if arity > 0 then
                  if length tys <> arity then unlowered ("the polymorphic " ^ x ^ " at " ^ Int.toString (length tys)
                                                          ^ " of its " ^ Int.toString arity ^ " types")
                  else
                    let
                      (* rhc's mutant SuspTypeArg: the first a slot's type *)
                      val args = case (fault, tys) of
                                   (SOME SuspTypeArg, t :: ts) => slotTy env t :: List.map (valTy env) ts
                                 | _ => List.map (valTy env) tys
                      val inst = typeArgs (x, args)
                      val fty = applyTy (ty, List.map TyArg tys)
                      val V = valTy env fty
                    in
                      case rep of
                        Value v => applyArgs (v ^ inst, fty, vals, c)
                      | Lazy s => letv (V, forceSusp (V, s ^ inst), fn fv => applyArgs (fv, stripEval fty, vals, c))
                      | Partial (v, pre) => applyArgs (v ^ typeArgs (x, pre @ args), fty, vals, c)
                      | _ => raise Fail "CoreToMid: a polymorphic cell"
                    end
                else if not (null tys) then unlowered ("the type arguments of " ^ x ^ ", which Mid binds at no type")
                else atomValue (env, Var x, fn (fv, fty) => applyArgs (fv, fty, vals, c))
              end
          | Lam (TyBinder _ :: _, _) =>
              (* a type lambda applied where it is written, as M15 wraps a
                 primitive: bound to a name, as a let binds it, and that
                 name applied *)
              if null tys then raise Fail "CoreToMid: a type lambda applied to no type"
              else
                let val x = "lambda " ^ freshVar ()
                in polyBind (env, x, typeOf env f, f, fn env' => app (env', Atom (Var x), args, c)) end
          | _ =>
              (* an expression of a polytype, applied to types first (M26) *)
              exp (env, f, {dup = false, tail = false, want = stripEval (typeOf env f),
                            k = fn fv => applyArgs (fv, stripEval (typeOf env f), args, c)})
        end

      (* the Mid function of a lambda of binders bs and body body, wanted at
         type want, named name (fresh where NONE) with label: its text and its
         name. Type binders come first, each a type variable of the function;
         a lambda of several value binders is curried, each function
         returning the next *)
      and fundef (env : env, name : string option, label : string, bs : binder list, body : exp, want : ty) : text * string =
        let
          (* a lambda whose body is a lambda of types after values, or of
             values after types alone, one function (RankNTypes, M26: a
             polymorphic result; no Core of rank 1 has either) *)
          val (bs, body) =
            case (List.rev bs, body) of
              (ValBinder _ :: _, Lam (bs' as TyBinder _ :: _, inner)) => (bs @ bs', inner)
            | (TyBinder _ :: _, Lam (bs' as ValBinder _ :: _, inner)) =>
                if List.all (fn TyBinder _ => true | _ => false) bs then (bs @ bs', inner) else (bs, body)
            | _ => (bs, body)
          val name = case name of SOME n => n | NONE => freshVar ()
          fun tyPrefix (TyBinder (a, _) :: rest, env, want, tvs) =
                (case stripEval want of
                   TForall (b, _, w) =>
                     let val m = freshTyvar ()
                     in tyPrefix (rest, bindTyvar (env, a, m), substTy ([(b, TVar a)], w), m :: tvs) end
                 | _ => raise Fail "CoreToMid: a type binder where no forall is wanted")
            | tyPrefix (rest, env, want, tvs) = (rest, env, want, List.rev tvs)
          val (bs, env', want', tvs) = tyPrefix (bs, env, stripEval want, [])
          val tyvars = if null tvs then "" else " [" ^ String.concatWith " " tvs ^ "]"
        in
          case bs of
            ValBinder (x, t) :: rest =>
              (case stripEval want' of
                 TFun (_, r) =>
                   let
                     val p = freshVar ()
                     val env'' = bindVal (env', x, slotBinding (t, p))
                     val code =
                       case rest of
                         [] => exp (env'', body, returning r)
                       | _ =>
                           if List.all (fn TyBinder _ => true | _ => false) rest
                              andalso not (case body of Lam (bs', _) => List.exists (fn ValBinder _ => true | _ => false) bs'
                                                      | _ => false)
                           then polyResult (env'', label, rest, body, r)
                           else
                             let val (def, inner) = fundef (env'', NONE, label, rest, body, r)
                             in Join [Str "(fun ", def, Str (" (return " ^ inner ^ "))")] end
                   in
                     (Join [Str ("(fn " ^ name ^ tyvars ^ " ((" ^ p ^ " : " ^ slotTy env'' t ^ ")) : " ^ valTy env'' r ^ " "
                                 ^ quote label ^ " "),
                            code, Str ")"],
                      name)
                   end
               | _ => raise Fail "CoreToMid: a value binder where no function is wanted")
          | TyBinder _ :: _ => unlowered "a lambda that binds a type after a value"
          | [] => unlowered "a function whose result is a polymorphic value that is no function"
        end

      (* a function's result that is a polymorphic value and no function
         (RankNTypes; D2 of the mid-proposals roadmap): the type binders tbs
         and body of `\x -> /\a -> e`, e no function, made the code of a
         local function of unit that abstracts the forall's variables,
         called under a Let at a scheme of variables of its own, whose
         variable is returned at no types, as a polymorphic value is.
         Simplify never puts such a call in place (`place`), which would
         lose the scheme *)
      and polyResult (env : env, label : string, tbs : binder list, body : exp, want : ty) : text =
        let
          fun peel (TyBinder (a, _) :: rest, env, want, tvs) =
                (case stripEval want of
                   TForall (b, _, w) =>
                     let val m = freshTyvar () in peel (rest, bindTyvar (env, a, m), substTy ([(b, TVar a)], w), m :: tvs) end
                 | _ => raise Fail "CoreToMid: a type binder where no forall is wanted")
            | peel (_, env, want, tvs) = (env, want, List.rev tvs)
          fun scheme tvs = "[" ^ String.concatWith " " tvs ^ "]"
          val (envC, wantC, tvsC) = peel (tbs, env, want, [])
          val (envL, wantL, tvsL) = peel (tbs, env, want, [])
          val code = freshVar ()
          val v = freshVar ()
        in
          Join [Str ("(fun (fn " ^ code ^ " " ^ scheme tvsC ^ " ((" ^ freshVar () ^ " : unit)) : " ^ valTy envC wantC ^ " "
                     ^ quote label ^ " "),
                exp (envC, body, returning wantC),
                Str (") (let (" ^ v ^ " : " ^ scheme tvsL ^ " " ^ valTy envL wantL ^ ") (app " ^ code ^ typeArgs (code, tvsL)
                     ^ " ()) (return " ^ v ^ ")))")]
        end

      (* let x : t = rhs, then k in the environment with x *)
      and bind (env : env, x : string, t : ty, rhs : exp, k : env -> text) : text =
        case (t, rhs) of
          (TForall _, _) => polyBind (env, x, t, rhs, k)
        | (_, Lam (bs, body)) =>
            if List.exists (fn ValBinder _ => true | _ => false) bs then
              let val (def, name) = fundef (env, NONE, x, bs, body, t)
              in Join [Str "(fun ", def, Str " ", k (bindVal (env, x, {rep = Value name, ty = t, arity = 0})), Str ")"] end
            else thunk (env, x, t, rhs, k)
        | (_, Atom (Var y)) => let val b = lookup (env, y) in k (bindVal (env, x, {rep = #rep b, ty = t, arity = #arity b})) end
        | (_, Atom (Lit l)) => k (bindVal (env, x, {rep = Value (constText l), ty = t, arity = 0}))
        | (_, Con (c, tys, atoms)) => con (env, c, tys, atoms, fn (a, _) => k (bindVal (env, x, {rep = Value a, ty = t, arity = 0})))
        | (_, Cast (e, _)) =>
            (* a cast erased: e bound at its own type, a lambda a function
               of it, and x given the cast's *)
            let val te = stripEval (typeOf env e)
            in
              if valTy env te = valTy env t then
                bind (env, x, te, e, fn env' => let val b = lookup (env', x)
                                                in k (bindVal (env', x, {rep = #rep b, ty = t, arity = #arity b})) end)
              else thunk (env, x, t, rhs, k)
            end
        | _ => thunk (env, x, t, rhs, k)

      (* a suspension of rhs, of type t, bound to x *)
      and thunk (env, x, t, rhs, k) =
        let
          val (def, code) = thunkCode (env, x, t, rhs, "")
          val V = valTy env t
          val s = freshVar ()
          val rest = k (bindVal (env, x, {rep = Lazy s, ty = t, arity = 0}))
        in
          Join [Str "(fun ", def, Str (" (let (" ^ s ^ " : (" ^ V ^ " susp)) " ^ makeSusp (V, code) ^ " "),
                markSelector (env, x, rhs, s, V, rest), Str "))"]
        end

      (* rest, after the suspension s (of type V susp) of x, whose code is
         rhs, is marked a selector for the collector, where rhs selects a
         field of a variable p by its shape (D17's C): p a local that the
         code captures -- not a global, not a letrec's cell -- of one type,
         whose value the program may evaluate elsewhere, so not a suspension
         a let made that this code alone names; and x not a selector the
         desugaring marked already, nor one nothing names *)
      and markSelector (env, x, rhs, s, V, rest : text) : text =
        case (if !selectorShapes then selected rhs else NONE) of
          NONE => rest
        | SOME (p, i) =>
            let
              val {rep, ty = pty, arity} = lookup (env, p)
              val local_ = case rep of
                             Lazy a => not (StringMap.member (!globalMid, a))
                           | Value a => not (StringMap.member (!globalMid, a))
                           | _ => false
              fun alone () =
                let val {counts, suspended, ...} = factsNow ()
                in StringMap.member (suspended, p) andalso StringMap.find (counts, p) = SOME 1 end
              fun markedAlready () = StringMap.member (#marked (factsNow ()), x)
              (* a suspension nothing names, which Mid would drop, and the
                 mark would keep *)
              fun unnamed () = not (StringMap.member (#counts (factsNow ()), x))
            in
              if isGlobal p orelse arity <> 0 orelse not local_ orelse alone () orelse markedAlready () orelse unnamed ()
              then rest
              else
                atomSlot (env, Var p, stripEval pty, fn tp =>
                  Join [Str ("(let (" ^ freshVar () ^ " : unit) (prim thunk_selector " ^ s ^ " " ^ tp ^ " " ^ Int.toString i
                             ^ " : ((" ^ V ^ " susp) * " ^ slotTy env (stripEval pty) ^ " * int) -> unit) "),
                        rest, Str ")"])
            end

      (* the code of a suspension of rhs, of type t: a function of unit *)
      and thunkCode (env, label, t, rhs, tyvars) : text * string =
        let
          val code = freshVar ()
          val V = valTy env t
          val body = thunkEntry (exp (env, rhs, {dup = true, tail = false, want = stripEval t, k = fn a => thunkExit (V, a)}))
        in
          (Join [Str ("(fn " ^ code ^ tyvars ^ " ((" ^ freshVar () ^ " : unit)) : " ^ V ^ " " ^ quote label ^ " "), body, Str ")"],
           code)
        end

      (* a binding of a polymorphic type: a polymorphic function, or a
         polymorphic suspension, one at every type *)
      and polyBind (env, x, t, rhs, k) =
        case rhs of
          Atom (Var y) => let val b = lookup (env, y) in k (bindVal (env, x, {rep = #rep b, ty = t, arity = #arity b})) end
        | Lam (bs, body) =>
            let
              val tyBinders = List.length (List.filter (fn TyBinder _ => true | _ => false) bs)
              fun prefix (TyBinder _ :: rest) = 1 + prefix rest | prefix _ = 0
              val n = prefix bs
            in
              if List.exists (fn ValBinder _ => true | _ => false) bs then
                let val (def, name) = fundef (env, NONE, x, bs, body, t)
                in Join [Str "(fun ", def, Str " ", k (bindVal (env, x, {rep = Value name, ty = t, arity = n})), Str ")"] end
              else if n <> tyBinders then raise Fail "CoreToMid: type binders apart"
              else
                let
                  (* a polymorphic suspension: its code abstracts the type variables *)
                  fun peel (TyBinder (a, _) :: rest, env, want, tvs) =
                        (case stripEval want of
                           TForall (b, _, w) => let val m = freshTyvar () in peel (rest, bindTyvar (env, a, m), substTy ([(b, TVar a)], w), m :: tvs) end
                         | _ => raise Fail "CoreToMid: no forall")
                    | peel (_, env, want, tvs) = (env, want, List.rev tvs)
                  val (env', t', tvs) = peel (bs, env, t, [])
                  val tyvars = " [" ^ String.concatWith " " tvs ^ "]"
                  val (def, code) = thunkCode (env', x, t', body, tyvars)
                  val V = valTy env' t'
                  val s = freshVar ()
                in
                  Join [Str "(fun ", def,
                        Str (" (let (" ^ s ^ " :" ^ tyvars ^ " (" ^ V ^ " susp)) " ^ makeSusp (V, code ^ "[" ^ commas tvs ^ "]") ^ " "),
                        k (bindVal (env, x, {rep = Lazy s, ty = t, arity = n})), Str "))"]
                end
            end
        | App (Atom (Var y), args) =>
            (* a polymorphic function at its first types: the name and those
               types, given the rest where it is used *)
            let
              val b = lookup (env, y)
              val tys = List.mapPartial (fn TyArg t => SOME t | ValArg _ => NONE) args
              val given = List.map (valTy env) tys
            in
              if length tys <> length args orelse length tys >= #arity b then
                unlowered ("the polymorphic " ^ x ^ ", bound to what is no type lambda")
              else
                case #rep b of
                  Value v => k (bindVal (env, x, {rep = Partial (v, given), ty = t, arity = #arity b - length tys}))
                | Partial (v, pre) => k (bindVal (env, x, {rep = Partial (v, pre @ given), ty = t, arity = #arity b - length tys}))
                | _ => unlowered ("the polymorphic " ^ x ^ ", a suspension at some of its types")
            end
        | _ =>
            (* any other expression of a polytype (RankNTypes, M26: a
               newtype's field a cast takes out, say): a lambda of the
               forall's types, the expression at them, a polymorphic
               suspension as above *)
            let
              fun binders (TForall (b, kd, w), acc) =
                    let val a = b ^ "'" ^ freshVar ()
                    in binders (stripEval (substTy ([(b, TVar a)], w)), (a, kd) :: acc) end
                | binders (_, acc) = List.rev acc
              val bs = binders (stripEval t, [])
            in
              if null bs then unlowered ("the polymorphic " ^ x ^ ", bound to what is no type lambda")
              else polyBind (env, x, t, Lam (List.map TyBinder bs, App (rhs, List.map (fn (a, _) => TyArg (TVar a)) bs)), k)
            end

      (* a letrec: its functions one group, its values suspensions made
         through cells (D6's A), each cell set once all are made *)
      and bindRec (env, bs, k) =
        let
          fun isFun (_, _, Lam (bs, _)) = List.exists (fn ValBinder _ => true | _ => false) bs
            | isFun _ = false
          val funs = List.filter isFun bs
          val vals = List.filter (not o isFun) bs
          val names = List.map (fn (x, _, _) => (x, freshVar ())) funs
          fun funEnv env = ListPair.foldl (fn ((x, t, Lam (lbs, _)), (_, n), env) =>
                                             bindVal (env, x, {rep = Value n, ty = t,
                                                               arity = length (List.filter (fn TyBinder _ => true | _ => false) lbs)})
                                           | (_, _, env) => env)
                                          env (funs, names)
          fun group env =
            joinWith " " (ListPair.map (fn ((x, t, Lam (lbs, body)), (_, n)) => #1 (fundef (env, SOME n, x, lbs, body, t))
                                         | _ => raise Fail "CoreToMid: no lambda")
                                       (funs, names))
          fun withFuns (env, rest : env -> text) : text =
            if null funs then rest env else Join [Str "(fun ", group env, Str " ", rest env, Str ")"]
        in
          if null vals then withFuns (funEnv env, k)
          else
            let
              val () = List.app (fn (x, t, _) => case t of TForall _ => unlowered ("the polymorphic " ^ x ^ " of a letrec") | _ => ()) vals
              (* a cell for each value, holding a placeholder until it is
                 set: a value of the erased type (any), cast to the cell's
                 (D12 of the mid-proposals roadmap) *)
              fun cells ([], env, acc) = finish (env, List.rev acc)
                | cells ((x, t, rhs) :: rest, env, acc) =
                    let val S = slotTy env t
                    in
                      letv ("any", "(prim unsafe_cast () : unit -> any)", fn a =>
                        letv (S, "(prim unsafe_cast " ^ a ^ " : any -> " ^ S ^ ")", fn p =>
                          letv ("(" ^ S ^ " ref)", "(prim ref_new " ^ p ^ " : " ^ S ^ " -> (" ^ S ^ " ref))", fn c =>
                            cells (rest, bindVal (env, x, {rep = Cell c, ty = t, arity = 0}), (x, t, rhs, c) :: acc))))
                    end
              and finish (cellEnv, made) =
                let
                  val cellEnv = funEnv cellEnv
                  (* each value's suspension, made in the environment of cells;
                     but a selector, by its shape, of a value of the group made
                     before it takes that value's suspension, which is what its
                     cell will hold, as its capture: so that the tuple is its
                     first field, where the collector looks (D17's C), and not
                     the cell *)
                  fun susps ([], acc) = sets (List.rev acc)
                    | susps ((x, t, rhs, c) :: rest, acc) =
                        let
                          val codeEnv =
                            case selected rhs of
                              SOME (p, _) =>
                                (case List.find (fn (y, _, _, _) => y = p) acc of
                                   SOME (_, pt, _, ps) => bindVal (cellEnv, p, {rep = Lazy ps, ty = pt, arity = 0})
                                 | NONE => cellEnv)
                            | NONE => cellEnv
                          val (def, code) = thunkCode (codeEnv, x, t, rhs, "")
                          val V = valTy cellEnv t
                          val s = freshVar ()
                        in
                          Join [Str "(fun ", def, Str (" (let (" ^ s ^ " : (" ^ V ^ " susp)) " ^ makeSusp (V, code) ^ " "),
                                susps (rest, (x, t, c, s) :: acc), Str "))"]
                        end
                  and sets made =
                    let
                      fun go [] = k (funEnv (List.foldl (fn ((x, t, _, s), env) => bindVal (env, x, {rep = Lazy s, ty = t, arity = 0}))
                                                        env made))
                        | go ((_, t, c, s) :: rest) =
                            let val S = slotTy cellEnv t
                            in letv ("unit", "(prim ref_set " ^ c ^ " " ^ s ^ " : ((" ^ S ^ " ref) * " ^ S ^ ") -> unit)", fn _ => go rest) end
                    in go made end
                in withFuns (cellEnv, fn _ => susps (made, [])) end
            in cells (vals, env, []) end
        end

      (* ---- Cases ---- *)

      and caseOf (env, scrut, b, alts, c) =
        let
          val st = stripEval (typeOf env scrut)
          val binderTy = if isUnlifted st then st else TEval st
        in
          exp (env, scrut, {dup = false, tail = false, want = st,
                            k = fn v => dispatch (bindVal (env, b, slotBinding (binderTy, v)), v, st, alts, c)})
        end

      and dispatch (env, v, st, alts, c) =
        let
          fun default () =
            case List.find (fn AltDefault _ => true | _ => false) alts of
              SOME (AltDefault rhs) => SOME rhs
            | _ => NONE
          fun bindFields (env, xs, fs, field : int -> (string -> text) -> text, k : env -> text) : text =
            let
              fun go (_, [], [], env) = k env
                | go (i, x :: xs, f :: fs, env) =
                    if x = "_" then go (i + 1, xs, fs, env)
                    (* the state token, erased, which typeOf still reads *)
                    else if isWorld f then go (i + 1, xs, fs, bindVal (env, x, slotBinding (f, "()")))
                    else field i (fn a => go (i + 1, xs, fs, bindVal (env, x, slotBinding (f, a))))
                | go _ = raise Fail "CoreToMid: binders and fields differ in number"
            in go (0, xs, fs, env) end
        in
          case st of
            TUTuple ts =>
              (case alts of
                 [AltUTuple (xs, rhs)] =>
                   let
                     val kept = List.filter (not o isWorld) ts
                     (* the position among the components Mid keeps *)
                     fun index i = length (List.filter (not o isWorld) (List.take (ts, i)))
                     fun field i k =
                       if isWorld (List.nth (ts, i)) then k "()"
                       else if length kept = 1 then k v
                       else letv (slotTy env (List.nth (ts, i)), "(select " ^ Int.toString (index i) ^ " " ^ v ^ ")", k)
                   in bindFields (env, xs, ts, field, fn env' => exp (env', rhs, c)) end
               | [AltDefault rhs] => exp (env, rhs, c)
               | _ => raise Fail "CoreToMid: the alternatives of an unboxed tuple")
          | _ =>
              case (spine st, alts) of
                (* a Bool evaluated and nothing asked of it: the alternative
                   once, the Bool already evaluated above (as an if, it would
                   be in both arms, and such cases nested, as a constructor's
                   strict Bool fields, Bools seq'd and the methods an
                   enumeration derives by its tags make them, would grow as
                   2^n; the haskell2010 roadmap's D42, (e)) *)
                ((TCon "Bool", []), [AltDefault rhs]) => exp (env, rhs, c)
              | ((TCon "Bool", []), _) =>
                  let
                    fun rhsOf name = case List.find (fn AltCon (k, _, _) => k = name | _ => false) alts of
                                       SOME (AltCon (_, _, rhs)) => rhs
                                     | _ => valOf (default ())
                  in
                    branching (env, c, fn c => Join [Str ("(if " ^ v ^ " "), exp (env, rhsOf "True", c), Str " ",
                                                     exp (env, rhsOf "False", c), Str ")"])
                  end
              | ((TCon tc, args), _) =>
                  (case tyconInfo tc of
                     SOME {shape = DataT cs, params, name} =>
                       let
                         val T = valTy env st
                         fun conBranch (env, k, ts, xs, rhs, c) =
                           let
                             val {tag, fields, ...} = conInfo k
                             (* M25: an existential constructor's hidden types are Mid's any here *)
                             val exs = existentials (params, fields)
                             val env = List.foldl (fn (a, env) => bindTyvar (env, a, "any")) env ts
                             val fs = instFields (params @ exs, args @ List.map TVar ts, fields)
                             val n = length fs
                             fun withArg body =
                               case n of
                                 0 => body (fn _ => fn k => k "()")
                               | 1 => letv (bindTy env (hd fs), "(decon " ^ Int.toString tag ^ " " ^ v ^ " : " ^ T ^ ")",
                                            fn a => body (fn _ => fn k => k a))
                               | _ => letv ("(" ^ String.concatWith " * " (List.map (slotTy env) fs) ^ ")",
                                            "(decon " ^ Int.toString tag ^ " " ^ v ^ " : " ^ T ^ ")",
                                            fn p => body (fn i => fn k => letv (bindTy env (List.nth (fs, i)),
                                                                                  "(select " ^ Int.toString i ^ " " ^ p ^ ")", k)))
                           in
                             if List.all (fn x => x = "_") xs then exp (env, rhs, c)
                             else withArg (fn field => bindFields (env, xs, fs, field, fn env' => exp (env', rhs, c)))
                           end
                         val conAlts = List.mapPartial (fn AltCon (k, xs, rhs) => SOME (k, [], xs, rhs)
                                                         | AltConEx (k, ts, xs, rhs) => SOME (k, ts, xs, rhs) | _ => NONE) alts
                         (* every constructor an arm: the count of the
                            type's constructors, kept once a type *)
                         val exhaustive = case conAlts of
                                            [] => null cs
                                          | (k, _, _, _) :: _ => length conAlts = #count (conInfo k)
                         (* the tag of a constructor of no field, written as
                            Mid's constant: its arm alone, since Lower, at
                            -O0, would take the constant apart in the others
                            too *)
                         val known = if String.isPrefix "(con0 " v then Int.fromString (String.extract (v, 6, NONE)) else NONE
                       in
                         case (cs, conAlts, known) of
                           ([_], [(k, ts, xs, rhs)], _) => conBranch (env, k, ts, xs, rhs, c)
                         | (_, [], _) => (case default () of SOME rhs => exp (env, rhs, c) | NONE => raise Fail "CoreToMid: no alternative")
                         | (_, _, SOME t) =>
                             (case List.find (fn (k, _, _, _) => #tag (conInfo k) = t) conAlts of
                                SOME (k, ts, xs, rhs) => conBranch (env, k, ts, xs, rhs, c)
                              | NONE => (case default () of SOME rhs => exp (env, rhs, c) | NONE => raiseBuiltin 0))
                         | _ =>
                             (* Mid's case on the tag (M29), whose switch Lower
                                makes: an arm a constructor, and the default
                                where the arms are not every constructor *)
                             branching (env, c, fn c =>
                               let
                                 val arms = List.map (fn (k, ts, xs, rhs) => Join [Str ("(" ^ Int.toString (#tag (conInfo k)) ^ " "),
                                                                                   conBranch (env, k, ts, xs, rhs, c), Str ")"])
                                                     conAlts
                                 val otherwise =
                                   if exhaustive then []
                                   else [Join [Str "(else ", case default () of SOME rhs => exp (env, rhs, c) | NONE => raiseBuiltin 0,
                                               Str ")"]]
                               in Join [Str ("(case " ^ v ^ " "), joinWith " " (arms @ otherwise), Str ")"] end)
                       end
                   | _ =>
                       (case (tc, List.filter (fn AltLit _ => true | _ => false) alts) of
                          (_, []) => (case default () of SOME rhs => exp (env, rhs, c) | NONE => raise Fail "CoreToMid: no alternative")
                        | (_, lits) =>
                            branching (env, c, fn c =>
                              let
                                val eqTy = if tc = "Integer" then "(IntInf.int * IntInf.int)" else "(int * int)"
                                fun chain [] = exp (env, valOf (default ()), c)
                                  | chain (AltLit (l, rhs) :: rest) =
                                      letv ("bool", "(prim poly_eq " ^ v ^ " " ^ constText l ^ " : " ^ eqTy ^ " -> bool)",
                                            fn bv => Join [Str ("(if " ^ bv ^ " "), exp (env, rhs, c), Str " ", chain rest, Str ")"])
                                  | chain (_ :: rest) = chain rest
                              in chain lits end)))
              | _ => (case default () of SOME rhs => exp (env, rhs, c) | NONE => raise Fail "CoreToMid: no alternative")
        end

      (* ---- Constructors ---- *)

      and con (env, k, tys, atoms, kk : string * ty -> text) : text =
        if not (null (existentials (#params (conInfo k), #fields (conInfo k)))) then conEx (env, k, tys, atoms, kk) else
        let
          val {tycon, tag, params, fields, ...} = conInfo k
          val t = apply (TCon tycon, tys)
          val T = valTy env t
          val fs = instFields (params, tys, fields)
        in
          atomSlots (env, atoms, fs,
                     fn [] => kk ("(con0 " ^ Int.toString tag ^ " : " ^ T ^ ")", t)
                      | [a] => letv (T, "(con " ^ Int.toString tag ^ " " ^ a ^ " : " ^ T ^ ")", fn v => kk (v, t))
                      | xs => letv ("(" ^ String.concatWith " * " (List.map (slotTy env) fs) ^ ")", "(tuple " ^ String.concatWith " " xs ^ ")",
                                    fn p => letv (T, "(con " ^ Int.toString tag ^ " " ^ p ^ " : " ^ T ^ ")", fn v => kk (v, t))))
        end

      (* M25: an existential constructor's value: its fields of hidden
         types cast to Mid's any, the erased type, as the datatype declares
         them (D12 of the mid-proposals roadmap) *)
      and conEx (env, k, tys, atoms, kk : string * ty -> text) : text =
        let
          val {tycon, tag, params, fields, ...} = conInfo k
          val exs = existentials (params, fields)
          val univ = List.take (tys, length params)
          val t = apply (TCon tycon, univ)
          val T = valTy env t
          val fsActual = instFields (params @ exs, tys, fields)
          val envE = List.foldl (fn ((a, _), env) => bindTyvar (env, a, "any")) env exs
          val fsErased = instFields (params, univ, fields)
          fun hides f = List.exists (fn (a, _) => List.exists (fn b => b = a) (freeTyVars f)) exs
          fun casts ([], [], [], acc) = (fn k => k (List.rev acc))
            | casts (x :: xs, fa :: fas, fe :: fes, acc) =
                if hides fe then
                  (fn k => letv (slotTy envE fe, "(prim unsafe_cast " ^ x ^ " : " ^ slotTy env fa ^ " -> " ^ slotTy envE fe ^ ")",
                                 fn y => casts (xs, fas, fes, y :: acc) k))
                else casts (xs, fas, fes, x :: acc)
            | casts _ = raise Fail "CoreToMid: an existential constructor's fields"
        in
          atomSlots (env, atoms, fsActual,
                     fn xs0 => casts (xs0, fsActual, fsErased, [])
                       (fn [] => kk ("(con0 " ^ Int.toString tag ^ " : " ^ T ^ ")", t)
                         | [a] => letv (T, "(con " ^ Int.toString tag ^ " " ^ a ^ " : " ^ T ^ ")", fn v => kk (v, t))
                         | xs => letv ("(" ^ String.concatWith " * " (List.map (slotTy envE) fsErased) ^ ")", "(tuple " ^ String.concatWith " " xs ^ ")",
                                       fn p => letv (T, "(con " ^ Int.toString tag ^ " " ^ p ^ " : " ^ T ^ ")", fn v => kk (v, t)))))
        end

      (* ---- Primitives ---- *)

      and prim (env, p, tys, atoms, c) : text =
        let
          val {ty = pty, ...} = case CorePrim.find p of SOME x => x | NONE => raise Fail ("CoreToMid: no primitive " ^ p)
          val inst = List.foldl (fn (t, TForall (a, _, b)) => substTy ([(a, t)], b) | (_, t) => t) pty tys
          (* the parameters a primitive is given, as many as its atoms, and
             what it gives: a result of a function type, as `raise` at one,
             is no more parameters *)
          fun params (TFun (q, r), n) = if n = 0 then ([], TFun (q, r)) else let val (qs, res) = params (r, n - 1) in (q :: qs, res) end
            | params (t, _) = ([], t)
          val (ps, res) = params (inst, length atoms)
          fun out (rhsTy, rhs) = letv (rhsTy, rhs, fn r => deliver (env, c, r, res))
          (* a primitive of Mid of the arguments Core keeps, the state token's dropped *)
          fun kept xs = ListPair.foldr (fn (x, q, acc) => if isWorld q then acc else x :: acc) [] (xs, ps)
          fun argText xs = case kept xs of [] => "()" | ks => String.concatWith " " ks
          (* a primitive of Mid of the arguments Core keeps, the state token's dropped *)
          fun mid (name, ty) =
            atomSlots (env, atoms, ps, fn xs => out (valTy env res, "(prim " ^ name ^ " " ^ argText xs ^ " : " ^ ty ^ ")"))
          fun midAs (name, ty, resTy) =
            atomSlots (env, atoms, ps, fn xs =>
              letv (resTy, "(prim " ^ name ^ " " ^ argText xs ^ " : " ^ ty ^ ")", fn r => deliver (env, c, r, res)))
          (* a primitive of Mid whose result the Core primitive does not give:
             it gives World, `()` *)
          fun midDrop (name, ty) =
            atomSlots (env, atoms, ps, fn xs =>
              letv ("bool", "(prim " ^ name ^ " " ^ argText xs ^ " : " ^ ty ^ ")", fn _ => deliver (env, c, "()", res)))
          fun call f = atomSlots (env, atoms, ps, fn xs => out (valTy env res, "(app " ^ f ^ " " ^ argText xs ^ ")"))
          (* a primitive of Mid whose real result is rounded to binary32 *)
          fun rounded (name, ty) =
            atomSlots (env, atoms, ps, fn xs =>
              letv ("real", "(prim " ^ name ^ " " ^ argText xs ^ " : " ^ ty ^ ")", fn r =>
                out ("real", "(prim real_to_single " ^ r ^ " : real -> real)")))
          fun notOf (name, ty) =
            atomSlots (env, atoms, ps, fn xs =>
              letv ("bool", "(prim " ^ name ^ " " ^ String.concatWith " " xs ^ " : " ^ ty ^ ")", fn b =>
                branching (env, c, fn c => Join [Str ("(if " ^ b ^ " "), deliver (env, c, "(con0 0 : bool)", res), Str " ",
                                                 deliver (env, c, "(con0 1 : bool)", res), Str ")"])))
          (* a generalised binding's selector and its tuple (D17's C), each one
             suspension at every type: marked at unit's, as the same object;
             where either is held otherwise, no mark *)
          fun polyMark () =
            let
              fun units (TForall (a, _, b)) = units (substTy ([(a, TCon "()")], b))
                | units t = t
              fun held (Var y, t) =
                    (case lookup (env, y) of
                       {rep = Lazy s, arity, ...} =>
                         SOME (s ^ (if arity = 0 then "" else typeArgs (y, List.tabulate (arity, fn _ => valTy env (TCon "()")))),
                               slotTy env (units t))
                     | _ => NONE)
                | held _ = NONE
            in
              case (atoms, tys) of
                ([x, t, Lit (LInt i), _], [a, b]) =>
                  (case (held (x, a), held (t, b)) of
                     (SOME (xs, xty), SOME (ts, tty)) =>
                       letv ("unit", "(prim thunk_selector " ^ xs ^ " " ^ ts ^ " " ^ IntInf.toString i ^ " : (" ^ xty ^ " * " ^ tty
                                     ^ " * int) -> unit)", fn _ => deliver (env, c, "()", res))
                   | _ => deliver (env, c, "()", res))
              | _ => raise Fail "CoreToMid: sel_mark's atoms"
            end
          val i2 = "(int * int)"
          val n2 = "(IntInf.int * IntInf.int)"
          val r2 = "(real * real)"
          fun suffix s = String.extract (p, size s, NONE)
          val S = case tys of [a] => slotTy env a | _ => ""
        in
          case p of
            "int_neg" => mid ("int_neg", "int -> int")
          | "int_neg_wrap" => mid ("int_neg_wrap", "int -> int")
          | "int_abs_wrap" => mid ("int_abs_wrap", "int -> int")
          | "int_notb" => mid ("int_notb", "int -> int")
          | "integer_to_int_wrap" => mid ("intinf_to_int_wrap", "IntInf.int -> int")
          | "int_eq" => mid ("poly_eq", i2 ^ " -> bool")
          | "int_ne" => notOf ("poly_eq", i2 ^ " -> bool")
          | "char_eq" => mid ("poly_eq", i2 ^ " -> bool")
          | "integer_eq" => mid ("poly_eq", n2 ^ " -> bool")
          | "integer_ne" => notOf ("poly_eq", n2 ^ " -> bool")
          | "integer_neg" => mid ("intinf_neg", "IntInf.int -> IntInf.int")
          | "integer_from_int" => mid ("intinf_from_int", "int -> IntInf.int")
          | "integer_to_int" => mid ("intinf_to_int", "IntInf.int -> int")
          | "char_ne" => notOf ("poly_eq", i2 ^ " -> bool")
          | "char_ord" => atomSlots (env, atoms, ps, fn [x] => deliver (env, c, x, res) | _ => raise Fail "char_ord")
          | "char_chr" => call "grtChr"
          | "con_tag" => atomSlots (env, atoms, ps, fn [x] => out ("int", "(tag " ^ x ^ ")") | _ => raise Fail "con_tag")
          | "tag_con" =>
              (* the type's table of constructors: Mid's case on the tag,
                 which Lower makes a switch, an arm a constructor; a tag of
                 none a case's fault *)
              (case tys of
                 [t] =>
                   let
                     val T = valTy env t
                     val n = case spine t of
                               (TCon tc, _) => (case tyconInfo tc of
                                                  SOME {shape = DataT cs, ...} => length cs
                                                | _ => raise Fail ("CoreToMid: tag_con of " ^ tc))
                             | _ => raise Fail "CoreToMid: tag_con of no data type"
                     fun arm c i = Join [Str ("(" ^ Int.toString i ^ " "),
                                         deliver (env, c, "(con0 " ^ Int.toString i ^ " : " ^ T ^ ")", res), Str ")"]
                   in
                     atomSlots (env, atoms, ps, fn [x] =>
                                                   branching (env, c, fn c =>
                                                     Join [Str ("(case " ^ x ^ " "),
                                                           joinWith " " (List.tabulate (n, arm c)
                                                                         @ [Join [Str "(else ", raiseBuiltin 0, Str ")"]]),
                                                           Str ")"])
                                                 | _ => raise Fail "tag_con")
                   end
               | _ => raise Fail "CoreToMid: tag_con's types")
          | "stable_cast" =>
              (* the value as one of the other type, unchanged: Mid's
                 unsafe_cast between the two values' types *)
              (case tys of
                 [a, b] =>
                   atomSlots (env, atoms, ps, fn [x] =>
                                                 out (valTy env b, "(prim unsafe_cast " ^ x ^ " : (" ^ valTy env a ^ ") -> ("
                                                                   ^ valTy env b ^ "))")
                                               | _ => raise Fail "stable_cast")
               | _ => raise Fail "CoreToMid: stable_cast's types")
          | "double_neg" => mid ("real_neg", "real -> real")
          | "double_eq" => mid ("real_eq", r2 ^ " -> bool")
          | "double_ne" => notOf ("real_eq", r2 ^ " -> bool")
          | "double_from_int" => mid ("int_to_real", "int -> real")
          | "double_to_str" => mid ("real_to_string", "real -> string")
          | "float_to_str" => mid ("real_to_string", "real -> string")
          | "float_neg" => mid ("real_neg", "real -> real")
          | "float_from_int" => rounded ("int_to_real", "int -> real")
          | "float_from_double" => mid ("real_to_single", "real -> real")
          | "float_to_double" => atomSlots (env, atoms, ps, fn [x] => deliver (env, c, x, res) | _ => raise Fail "float_to_double")
          | "str_extract" => mid ("string_extract", "(string * int * int) -> string")
          | "h_open" => call "grtOpen"
          | "h_close" => midDrop ("file_close", "int -> bool")
          | "h_read" => call "grtRead"
          | "h_write" => mid ("file_write", "(int * string) -> bool")
          | "h_flush" => midDrop ("file_flush", "int -> bool")
          | "h_error" => mid ("file_error", "unit -> string")
          | "interleave" =>
              (* a lazy let of the action run with a state of its own, so
                 that its suspension is the form's, as any other *)
              (case (tys, atoms) of
                 ([a], [act, w]) =>
                   let
                     val r = "rhc'interleaved"
                     val w' = "rhc'world"
                     val run = Case (Prim ("real_world", [], []), w',
                                     [AltDefault (Case (App (Atom act, [ValArg (Var w')]), "rhc'result",
                                                        [AltUTuple (["_", "rhc'value"], Atom (Var "rhc'value"))]))])
                   in exp (env, Let (r, a, run, UTuple [w, Var r]), c) end
               | _ => raise Fail "interleave")
          | "str_size" => mid ("string_size", "string -> int")
          | "str_byte" =>
              atomSlots (env, atoms, ps, fn xs =>
                letv ("char", "(prim string_sub " ^ String.concatWith " " xs ^ " : (string * int) -> char)", fn ch =>
                  out ("int", "(prim char_ord " ^ ch ^ " : char -> int)")))
          | "str_concat" => mid ("string_concat", "(string * string) -> string")
          | "str_from_char" => call "grtUtf8"
          | "print_str" => midAs ("print", "string -> unit", "unit")
          | "print_err" => midAs ("print_err", "string -> unit", "unit")
          | "exit" => midAs ("exit", "int -> unit", "unit")
          | "ref_new" => midAs ("ref_new", S ^ " -> (" ^ S ^ " ref)", "(" ^ S ^ " ref)")
          | "ref_get" => midAs ("ref_get", "(" ^ S ^ " ref) -> " ^ S, S)
          | "ref_set" => midAs ("ref_set", "((" ^ S ^ " ref) * " ^ S ^ ") -> unit", "unit")
          | "real_world" => deliver (env, c, "()", res)
          | "sel_mark" =>
              (case (tys, atoms) of
                 ([TForall _, _], _) => polyMark ()
               | ([_, TForall _], _) => polyMark ()
               | ([a, b], _) => midAs ("thunk_selector", "(" ^ slotTy env a ^ " * " ^ slotTy env b ^ " * int) -> unit", "unit")
               | _ => raise Fail "CoreToMid: sel_mark's types")
          | "raise" => atomSlots (env, atoms, ps, fn [e] => Str ("(raise " ^ e ^ ")") | _ => raise Fail "raise")
          | "raise_io" => atomSlots (env, atoms, ps, fn (e :: _) => Str ("(raise " ^ e ^ ")") | _ => raise Fail "raise_io")
          | "exn_error" => atomSlots (env, atoms, ps, fn [s] => out ("exn", "(mkexn grtErrorCall " ^ s ^ ")") | _ => raise Fail "exn_error")
          | "exn_io" =>
              atomSlots (env, atoms, ps, fn [s] =>
                letv ("(string * int * string * int)", "(tuple " ^ s ^ " 0 \"\" ~1)", fn t => out ("exn", "(mkexn grtIOError " ^ t ^ ")"))
                | _ => raise Fail "exn_io")
          | "exn_io_full" =>
              atomSlots (env, atoms, ps, fn [code, text, file, h] =>
                letv ("(string * int * string * int)", "(tuple " ^ text ^ " " ^ code ^ " " ^ file ^ " " ^ h ^ ")", fn t =>
                  out ("exn", "(mkexn grtIOError " ^ t ^ ")"))
                | _ => raise Fail "exn_io_full")
          | "exn_io_code" => call "grtIoCode"
          | "exn_io_file" => call "grtIoFile"
          | "exn_io_handle" => call "grtIoHandle"
          | "str_eq" => mid ("string_eq", "(string * string) -> bool")
          | "double_pow" => mid ("real_pow", "(real * real) -> real")
          | "arr_new" => midAs ("array_new", "(int * " ^ S ^ ") -> (" ^ S ^ " array)", "(" ^ S ^ " array)")
          | "arr_set" => midAs ("array_update", "((" ^ S ^ " array) * int * " ^ S ^ ") -> unit", "unit")
          | "arr_read" => midAs ("array_sub", "((" ^ S ^ " array) * int) -> " ^ S, S)
          | "arr_size" => mid ("array_length", "(" ^ S ^ " array) -> int")
          | "arr_get" =>
              (* the cell's suspension, forced: a primitive gives a value *)
              atomSlots (env, atoms, ps, fn xs =>
                letv (S, "(prim array_sub " ^ argText xs ^ " : ((" ^ S ^ " array) * int) -> " ^ S ^ ")", fn sv =>
                  letv (valTy env res, forceSusp (valTy env res, sv), fn v => deliver (env, c, v, res))))
          | "exn_pattern" => atomSlots (env, atoms, ps, fn [s] => out ("exn", "(mkexn grtPatternMatchFail " ^ s ^ ")") | _ => raise Fail "exn_pattern")
          | "exn_kind" => call "grtExnKind"
          | "exn_name" => call "grtExnName"
          | "exn_message" => call "grtExnMessage"
          | "catch" =>
              (case (tys, atoms) of
                 ([a], [act, h, _]) =>
                   let
                     val R = slotTy env a
                     val actTy = "(unit -> " ^ R ^ ")"
                   in
                     atomSlot (env, act, List.nth (ps, 0), fn sAct =>
                       atomSlot (env, h, List.nth (ps, 1), fn sH =>
                         branching (env, c, fn c =>
                           let val x = freshVar ()
                           in
                             Join [Str ("(handle " ^ x ^ " "),
                                   letv (actTy, forceSusp (actTy, sAct), fn f => letv (R, "(app " ^ f ^ " ())", fn r => deliver (env, c, r, res))),
                                   Str " ",
                                   letv ("(exn -> " ^ actTy ^ ")", forceSusp ("(exn -> " ^ actTy ^ ")", sH), fn g =>
                                     letv (actTy, "(app " ^ g ^ " " ^ x ^ ")", fn f =>
                                       letv (R, "(app " ^ f ^ " ())", fn r => deliver (env, c, r, res)))),
                                   Str ")"]
                           end)))
                   end
               | _ => raise Fail "catch")
          | _ =>
              if String.isPrefix "integer_" p then
                let val op' = suffix "integer_"
                in
                  if member (op', ["lt", "le", "gt", "ge"]) then mid ("intinf_" ^ op', n2 ^ " -> bool")
                  else mid ("intinf_" ^ op', n2 ^ " -> IntInf.int")
                end
              else if String.isPrefix "word_" p orelse String.isPrefix "word64_" p then
                (* Word and Word64 (the haskell2010 roadmap's D22): Mid's
                   primitives of the same names, equality poly_eq's *)
                let
                  val w64 = String.isPrefix "word64_" p
                  val T = if w64 then "Word64.word" else "word"
                  val T2 = "(" ^ T ^ " * " ^ T ^ ")"
                  val op' = suffix (if w64 then "word64_" else "word_")
                in
                  case op' of
                    "eq" => mid ("poly_eq", T2 ^ " -> bool")
                  | "ne" => notOf ("poly_eq", T2 ^ " -> bool")
                  | "from_int" => mid (p, "int -> " ^ T)
                  | "to_int" => mid (p, T ^ " -> int")
                  | "to_int_x" => mid (p, T ^ " -> int")
                  | _ =>
                      if member (op', ["neg", "notb"]) then mid (p, T ^ " -> " ^ T)
                      else if member (op', ["lt", "le", "gt", "ge"]) then mid (p, T2 ^ " -> bool")
                      else if w64 andalso member (op', ["lsl", "lsr", "asr"]) then mid (p, "(Word64.word * word) -> Word64.word")
                      else mid (p, T2 ^ " -> " ^ T)
                end
              else if String.isPrefix "int64_" p then
                (* Int64, a Word64's bits read signed (D22): Mid's int64
                   primitive of word64_to_int64's, a quotient's back *)
                atomSlots (env, atoms, ps, fn xs =>
                  case xs of
                    [a, b] =>
                      letv ("Int64.int", "(prim word64_to_int64 " ^ a ^ " : Word64.word -> Int64.int)", fn a' =>
                        letv ("Int64.int", "(prim word64_to_int64 " ^ b ^ " : Word64.word -> Int64.int)", fn b' =>
                          let val I2 = "(Int64.int * Int64.int)"
                          in
                            if member (suffix "int64_", ["lt", "le", "gt", "ge"])
                            then out (valTy env res, "(prim " ^ p ^ " " ^ a' ^ " " ^ b' ^ " : " ^ I2 ^ " -> bool)")
                            else letv ("Int64.int", "(prim " ^ p ^ " " ^ a' ^ " " ^ b' ^ " : " ^ I2 ^ " -> Int64.int)", fn r =>
                                   out ("Word64.word", "(prim word64_from_int64 " ^ r ^ " : Int64.int -> Word64.word)"))
                          end))
                  | _ => raise Fail "CoreToMid: int64's atoms")
              else if String.isPrefix "int_" p orelse String.isPrefix "char_" p then
                let val op' = if String.isPrefix "int_" p then suffix "int_" else suffix "char_"
                in
                  if member (op', ["lt", "le", "gt", "ge"]) then mid ("int_" ^ op', i2 ^ " -> bool")
                  else mid ("int_" ^ op', i2 ^ " -> int")
                end
              else if String.isPrefix "double_" p orelse String.isPrefix "float_" p then
                let
                  val float = String.isPrefix "float_" p
                  val op' = if float then suffix "float_" else suffix "double_"
                  (* the result of Mid's primitive, rounded where the type is Float *)
                  fun real (name, ty) = if float then rounded (name, ty) else mid (name, ty)
                  val elementary = ["sqrt", "exp", "sin", "cos", "tan", "atan", "sinh", "cosh", "tanh"]
                in
                  if member (op', ["lt", "le", "gt", "ge"]) then mid ("real_" ^ op', r2 ^ " -> bool")
                  else if op' = "eq" then mid ("real_eq", r2 ^ " -> bool")
                  else if op' = "ne" then notOf ("real_eq", r2 ^ " -> bool")
                  else if member (op', elementary) then real ("real_" ^ op', "real -> real")
                  else
                    case op' of
                      "log" => real ("real_ln", "real -> real")
                    | "truncate" => mid ("real_trunc", "real -> int")
                    | "floor" => mid ("real_floor", "real -> int")
                    | "ceiling" => mid ("real_ceil", "real -> int")
                    | "round" =>
                        atomSlots (env, atoms, ps, fn xs =>
                          letv ("real", "(prim real_round_r " ^ argText xs ^ " : real -> real)", fn r =>
                            out ("int", "(prim real_trunc " ^ r ^ " : real -> int)")))
                    | "is_nan" => mid ("real_is_nan", "real -> bool")
                    | "is_infinite" => call "grtIsInfinite"
                    | "is_negative_zero" => call "grtIsNegativeZero"
                    | "is_denormalized" =>
                        atomSlots (env, atoms, ps, fn xs =>
                          out ("bool", "(app grtIsDenormal " ^ argText xs ^ " "
                                       ^ (if float then "1.1754943508222875E~38" else "2.2250738585072014E~308") ^ ")"))
                    | "decode" => atomSlots (env, atoms, ps, fn xs =>
                                    out ("(int * int)", "(app grtDecode " ^ argText xs ^ " " ^ (if float then "24" else "53") ^ ")"))
                    | "encode" =>
                        atomSlots (env, atoms, ps, fn xs =>
                          case xs of
                            [m, e] =>
                              letv ("real", "(prim int_to_real " ^ m ^ " : int -> real)", fn r =>
                                if float then
                                  letv ("real", "(prim real_ldexp " ^ r ^ " " ^ e ^ " : (real * int) -> real)", fn x =>
                                    out ("real", "(prim real_to_single " ^ x ^ " : real -> real)"))
                                else out ("real", "(prim real_ldexp " ^ r ^ " " ^ e ^ " : (real * int) -> real)"))
                          | _ => raise Fail "encode")
                    | _ => real ("real_" ^ op', r2 ^ " -> real")
                end
              else
                case CorePrim.familyOf p of
                  SOME ({name = fam, ...}, {mid = f, ...}) =>
                    ((if member (fam, !familiesUsed) then () else familiesUsed := fam :: !familiesUsed); call f)
                | NONE => raise Fail ("CoreToMid: no lowering of the primitive " ^ p)
        end


      (* ---- The program ---- *)

      val empty : env = {vals = StringMap.empty, tyvars = StringMap.empty}
      fun leadingForalls (TForall (_, _, b)) = 1 + leadingForalls b
        | leadingForalls _ = 0
      fun isFunction (Lam (bs, _)) = List.exists (fn ValBinder _ => true | _ => false) bs
        | isFunction _ = false
      fun isLiteral (Atom (Lit _)) = true
        | isLiteral _ = false

      val vals = List.mapPartial (fn Val v => SOME v | _ => NONE) prog
      val globals = List.map (fn (x, t, e) => (x, t, e, fresh "g")) vals
      (* each import of another unit, a global of the text, as its unit made
         it *)
      fun abiOf x =
        case List.find (fn (n, _) => n = x) (getOpt (imports, [])) of
          SOME (_, a) => a
        | NONE => raise Unsupported ("an import whose making no interface gives: " ^ x)
      val importGlobals =
        List.mapPartial (fn Import (x, t) => SOME (x, t, fresh "g", abiOf x) | _ => NONE) prog
      val genv =
        List.foldl (fn ((x, t, e, g), env) =>
                      bindVal (env, x, {rep = if isFunction e then Value g
                                              else case e of Atom (Lit l) => Value (constText l) | _ => Lazy g,
                                        ty = t, arity = leadingForalls t}))
                   empty globals
      val genv =
        List.foldl (fn ((x, t, g, a), env) =>
                      bindVal (env, x, {rep = case a of Suspension => Lazy g | _ => Value g, ty = t, arity = leadingForalls t}))
                   genv importGlobals
      val () = globalMid := List.foldl (fn (g, m) => StringMap.insert (m, g, ()))
                              StringMap.empty (List.map #4 globals @ List.map #3 importGlobals)
      (* D37: each box a whole dictionary's cast unfolds made transparent,
         its values its field's, before any is lowered; one of another unit
         that unit made a box cannot be *)
      val () =
        let
          fun erased (env, x, t) = bindVal (env, x, {rep = Erased, ty = t, arity = 0})
          fun walk (env, e, acc) =
            case e of
              Atom _ => acc
            | App (f, _) => walk (env, f, acc)
            | Lam (bs, b) =>
                walk (List.foldl (fn (TyBinder (a, _), env) => bindTyvar (env, a, "'?")
                                   | (ValBinder (x, t), env) => erased (env, x, t)) env bs, b, acc)
            | Let (x, t, r, b) => walk (erased (env, x, t), b, walk (env, r, acc))
            | LetRec (bs, b) =>
                let val env' = List.foldl (fn ((x, t, _), env) => erased (env, x, t)) env bs
                in walk (env', b, List.foldl (fn ((_, _, r), acc) => walk (env', r, acc)) acc bs) end
            | Case (scrut, b, alts) =>
                let
                  val st = stripEval (typeOf env scrut)
                  val env' = erased (env, b, if isUnlifted st then st else TEval st)
                  fun alt (AltCon (k, xs, r), acc) =
                        let val {params, fields, ...} = conInfo k
                        in walk (ListPair.foldl (fn (x, f, env) => erased (env, x, f)) env' (xs, instFields (params, #2 (spine st), fields)),
                                 r, acc)
                        end
                    | alt (AltConEx (k, ts, xs, r), acc) =
                        (* M25: the hidden types bound as a lambda's are *)
                        let
                          val {params, fields, ...} = conInfo k
                          val envT = List.foldl (fn (a, env) => bindTyvar (env, a, "'?")) env' ts
                          val fs = instFields (params @ existentials (params, fields), #2 (spine st) @ List.map TVar ts, fields)
                        in walk (ListPair.foldl (fn (x, f, env) => erased (env, x, f)) envT (xs, fs), r, acc) end
                    | alt (AltUTuple (xs, r), acc) =
                        (case st of
                           TUTuple ts => walk (ListPair.foldl (fn (x, t, env) => erased (env, x, t)) env' (xs, ts), r, acc)
                         | _ => walk (env', r, acc))
                    | alt (AltLit (_, r), acc) = walk (env', r, acc)
                    | alt (AltDefault r, acc) = walk (env', r, acc)
                in List.foldl alt (walk (env, scrut, acc)) alts end
            | Cast (b, t) =>
                let
                  val from = stripEval (typeOf env b)
                  val acc = walk (env, b, acc)
                in
                  case (spine from, spine t) of
                    ((TCon x, _), (TCon y, _)) =>
                      if x = y andalso not (equalTy (from, t)) andalso
                         (case tyconInfo x of SOME {shape = DataT _, ...} => true | _ => false)
                      then (case unfoldedBetween (from, t) of SOME ns => ns @ acc | NONE => acc)
                      else acc
                  | _ => acc
                end
            | _ => acc
          val unfolded = List.foldl (fn ((_, _, e, _), acc) => walk (genv, e, acc)) [] globals
        in
          List.app (fn n =>
                      case tyconInfo n of
                        SOME {name, params, shape = BoxT b} =>
                          if List.exists (fn (m, _) => m = n) newtypes then
                            raise Unsupported ("a whole dictionary cast through the newtype " ^ n ^ " of another unit, which " ^
                                               "that unit makes a box, not transparent (D37)")
                          else tycons := StringMap.insert (!tycons, n, {name = name, params = params, shape = ClearT b})
                      | _ => ())
            unfolded
        end
      (* an import declared at its scheme, the exporter's: its type under
         its leading foralls, a suspension's in its susp; the expression a
         placeholder the client drops *)
      fun importText (_, t, g, a) =
        let
          fun peel (t, env, tvs) =
            case stripEval t of
              TForall (b, _, w) => let val m = freshTyvar () in peel (w, bindTyvar (env, b, m), m :: tvs) end
            | t' => (env, t', List.rev tvs)
          val (env, body, tvs) = peel (t, genv, [])
          val V = valTy env body
          val scheme = (if null tvs then "" else "[" ^ String.concatWith " " tvs ^ "] ")
                       ^ (case a of Suspension => "(" ^ V ^ " susp)" | _ => V)
        in "(val " ^ g ^ " : " ^ scheme ^ " (return ()))\n" end

      (* the datatypes, each with its type variables *)
      fun datatypeText (t, ps, cs) =
        let
          val tvs = List.map (fn _ => freshTyvar ()) ps
          val env = ListPair.foldl (fn ((a, _), m, env) => bindTyvar (env, a, m)) empty (ps, tvs)
          val name = #name (valOf (tyconInfo t))
          fun conText (i, (c, fields)) =
            let val env = List.foldl (fn ((a, _), env) => bindTyvar (env, a, "any")) env (existentials (ps, fields))   (* M25 *)
            in
            "(" ^ Int.toString i ^ " " ^ quote c
            ^ (case fields of
                 [] => ""
               | _ => " : " ^ String.concatWith " * " (List.map (slotTy env) fields)) ^ ")"
            end
        in
          "(datatype " ^ name ^ " (" ^ String.concatWith " " tvs ^ ") "
          ^ String.concatWith " " (ListPair.map conText (List.tabulate (length cs, fn i => i), cs)) ^ ")\n"
        end
      val datatypes =
        List.mapPartial (fn Data (t, ps, cs) => SOME (datatypeText (t, ps, cs))
                          | Newtype (t, ps, c, field) =>
                              if boxedNewtype t then
                                let
                                  val tvs = List.map (fn _ => freshTyvar ()) ps
                                  val env = ListPair.foldl (fn ((a, _), m, env) => bindTyvar (env, a, m)) empty (ps, tvs)
                                in
                                  SOME ("(datatype " ^ #name (valOf (tyconInfo t)) ^ " (" ^ String.concatWith " " tvs ^ ") (0 "
                                        ^ quote c ^ " : " ^ valTy env field ^ "))\n")
                                end
                              else NONE
                          | _ => NONE)
                        prog

      (* the functions of the top level, one group *)
      val functions =
        List.mapPartial (fn (x, t, e as Lam (bs, body), g) =>
                              if isFunction e then (current := (e, NONE); SOME (#1 (fundef (genv, SOME g, x, bs, body, t)))
                                                                           handle Unsupported m => raise Unsupported ("in val " ^ x ^ ": " ^ m))
                              else NONE
                          | _ => NONE)
                        globals

      (* the place of each value of the top level among them, the order their
         globals are made in *)
      val placeOf = #2 (List.foldl (fn ((x, _, _, _), (i, m)) => (i + 1, StringMap.insert (m, x, i))) (0, StringMap.empty) globals)
      (* a value of the top level that is another, by name *)
      fun aliasOf p =
        let
          fun go (p, seen) =
            case List.find (fn Val (y, _, _) => y = p | _ => false) prog of
              SOME (Val (_, _, Atom (Var q))) => if isGlobal q andalso not (member (q, p :: seen)) then go (q, p :: seen) else p
            | _ => p
        in go (p, []) end
      (* the CAF a CAF x selects a field of, by its shape: one made before
         x, of one type, which the program names more than once (what x
         alone names is evaluated by x alone, and no collection could give
         x its field); SOME (its name, its type, its global, the field) *)
      fun cafSelected (x, rhs) =
        case selected rhs of
          SOME (p, i) =>
            let val q = aliasOf p
            in
              case (StringMap.find (placeOf, q), StringMap.find (placeOf, x), StringMap.find (#vals genv, q)) of
                (SOME a, SOME b, SOME {rep = Lazy gq, ty, arity = 0}) =>
                  if a < b andalso globalCount q >= 2 then SOME (p, ty, gq, i) else NONE
              | _ => NONE
            end
        | NONE => NONE

      (* each value of the top level that is no function: a suspension in a
         global, its code reading the others when it runs (a CAF), or a
         literal *)
      fun cafText (x, t, e, g) =
        if isFunction e then NONE
        else
          case e of
            Atom (Lit l) => SOME (Str ("(val " ^ g ^ " : " ^ valTy genv t ^ " (return " ^ constText l ^ "))\n"))
          | _ =>
              let
                val () = current := (e, NONE)
                fun peel (Lam (bs, body), TForall _) =
                      let
                        fun go (TyBinder (a, _) :: rest, env, want, tvs) =
                              (case want of
                                 TForall (b, _, w) => let val m = freshTyvar () in go (rest, bindTyvar (env, a, m), substTy ([(b, TVar a)], w), m :: tvs) end
                               | _ => raise Fail "CoreToMid: no forall")
                          | go ([], env, want, tvs) = (env, want, List.rev tvs, body)
                          | go _ = unlowered ("the polymorphic CAF " ^ x)
                      in go (bs, genv, t, []) end
                  | peel (e, TForall _) = unlowered ("the polymorphic " ^ x ^ ", bound to what is no type lambda")
                  | peel (e, t) = (genv, t, [], e)
                val (env, t', tvs, rhs) = peel (e, t)
                val V = valTy env t'
                val scheme = (if null tvs then "" else "[" ^ String.concatWith " " tvs ^ "] ") ^ "(" ^ V ^ " susp)"
              in
                case (tvs, cafSelected (x, rhs)) of
                  ([], SOME (p, pty, gp, i)) =>
                    (* a selector of a CAF made before it (D17's C at the top
                       level): its code takes the CAF from what it captures,
                       not from its global, so that the collector finds
                       the CAF in the selector's first field, and it is
                       marked *)
                    let
                      val P = valTy env (stripEval pty)
                      val tv = freshVar ()
                      val (def, code) = thunkCode (bindVal (env, p, {rep = Lazy tv, ty = pty, arity = 0}), x, t', rhs, "")
                      val s = freshVar ()
                    in
                      SOME (Join [Str ("(val " ^ g ^ " : " ^ scheme ^ " (let (" ^ tv ^ " : (" ^ P ^ " susp)) (prim unsafe_cast " ^ gp
                                       ^ " : (" ^ P ^ " susp) -> (" ^ P ^ " susp)) (fun "),
                                  def,
                                  Str (" (let (" ^ s ^ " : (" ^ V ^ " susp)) " ^ makeSusp (V, code) ^ " (let (" ^ freshVar ()
                                       ^ " : unit) (prim thunk_selector " ^ s ^ " " ^ tv ^ " " ^ Int.toString i ^ " : ((" ^ V
                                       ^ " susp) * (" ^ P ^ " susp) * int) -> unit) (return " ^ s ^ "))))))\n")])
                    end
                | _ =>
                    let val (def, code) = thunkCode (env, x, t', rhs, "")
                    in SOME (Join [Str ("(val " ^ g ^ " : " ^ scheme ^ " (fun "), def, Str (" (return " ^ makeSusp (V, code) ^ ")))\n")]) end
              end

      val cafs = List.mapPartial (fn v as (x, _, _, _) => cafText v handle Unsupported m => raise Unsupported ("in val " ^ x ^ ": " ^ m))
                                 globals

      (* main, run under a handler that says what no handler took and ends
         with status 1, as Core's interpreter does *)
      val main =
        case List.find (fn (x, _, _, _) => x = "main") globals of
          NONE => Str ""
        | SOME (_, t, _, _) =>
            let
              val R = case stripEval t of TFun (_, r) => valTy genv r | _ => raise Fail "CoreToMid: main is no function"
              val x = freshVar ()
              val run =
                atomValue (genv, Var "main", fn (m, _) => letv (R, "(app " ^ m ^ " ())", fn _ => Str "(return ())"))
              val handler =
                letv ("string", "(app grtExnName " ^ x ^ ")", fn n =>
                  letv ("string", "(app grtEndText " ^ x ^ ")", fn msg =>
                    letv ("string", "(prim string_concat \"rhc: bottom: \" " ^ n ^ " : (string * string) -> string)", fn a =>
                      letv ("string", "(prim string_concat " ^ a ^ " \": \" : (string * string) -> string)", fn b =>
                        letv ("string", "(prim string_concat " ^ b ^ " " ^ msg ^ " : (string * string) -> string)", fn d =>
                          letv ("string", "(prim string_concat " ^ d ^ " \"\\n\" : (string * string) -> string)", fn e =>
                            letv ("unit", "(prim print_err " ^ e ^ " : string -> unit)", fn _ =>
                              letv ("unit", "(prim exit 1 : int -> unit)", fn _ => Str "(return ())"))))))))
            in Join [Str ("(do () (handle " ^ x ^ " "), run, Str " ", handler, Str "))\n"] end
    in
      {text = flatten (Join (List.map Str (datatypes @ [prelude]
                                           @ List.mapPartial (fn {name, midText, ...} : CorePrimFamily.family =>
                                                                if member (name, !familiesUsed) then SOME midText else NONE)
                                                             CorePrim.families
                                           @ List.map integerDef (List.rev (!integerLits))
                                           @ List.map importText importGlobals)
                             @ (if null functions then [] else [Join [Str "(funs\n  ", joinWith "\n  " functions, Str ")\n"]])
                             @ cafs @ [main])),
       names = List.map (fn (x, _, _, g) => (x, g)) globals @ List.map (fn (x, _, g, _) => (x, g)) importGlobals
               @ List.map (fn g => (g, g)) shared,
       abi = List.map (fn (x, _, e, _) => (x, if isFunction e then Function
                                               else case e of Atom (Lit _) => Literal | _ => Suspension)) globals
             @ (if makesShared then List.map (fn g => (g, Literal)) shared else []),
       boxed = List.mapPartial (fn Newtype (t, _, _, _) =>
                                    if List.exists (fn (n, _) => n = t) newtypes then NONE
                                    else SOME (t, case tyconInfo t of
                                                    SOME {shape = ClearT _, ...} => Clear
                                                  | SOME {shape = BoxT _, ...} => Box
                                                  | _ => Bare)
                                 | _ => NONE) prog}
    end

  fun program ({fault}, prog) = #text (compile ({fault = fault, imports = NONE, makesShared = true, newtypes = []}, prog))
  fun unit ({fault, imports, makesShared, newtypes}, prog) =
    compile ({fault = fault, imports = SOME imports, makesShared = makesShared, newtypes = newtypes}, prog)
end
