(* Core to Mid (coretomid_sig.sml): Mid's syntax made from Core, in A-normal
   form by continuations. An expression is translated with what is to be
   done with its value, a continuation, which knows the Core type it wants
   and whether it may be copied into each branch (a return or a jump) or
   needs a join point. A variable of Core is held in Mid as its value, a
   suspension of it, a cell holding the suspension (in a letrec), or nothing
   (the state token). Mid's types are Ty's nodes, made as they are needed,
   and each datatype is registered as it is declared (Ty.bindDatatypeDirect);
   a variable, a label and a type variable each takes a stamp where it is
   made, in the order Core to Mid makes them. *)
structure CoreToMid : CORE_TO_MID =
struct
  open Core
  structure M = Mid

  datatype fault = ThunkInSlot | ForceBehindCast | SuspTypeArg

  (* whether Core to Mid holds what it makes to its rules, which rhc sets
     at lint level 2; and what a breach of one is *)
  val checking = ref false
  val selectorShapes = ref true
  exception Breach of string

  (* a type with susp at its head: a slot's, which no type argument is (D4:
     a type variable stands for a value; the lead's ruling of M28's last
     rule, which lives here, not in MidLint, since SML uses its polymorphic
     functions at T susp) *)
  fun isSuspType (t : Ty.ty) : bool =
    case Ty.view t of
      Ty.Con (s, _, _) => s = #stamp Types.suspTycon
    | _ => false

  exception Unsupported of string

  datatype abi = Function | Suspension | Literal
  datatype layout = Bare | Box | Clear

  (* ---- What is not lowered ---- *)

  (* a form of polymorphism Mid's types do not say, or Core to Mid does not
     yet: a function of a forall, a type after a value, a polymorphic value
     of a letrec or one that is no type lambda *)
  fun unlowered what = raise Unsupported (what ^ ": a form of polymorphism Core to Mid does not lower")

  (* ---- Mid's types that Core to Mid names ---- *)

  fun builtinTy (c : Types.tycon) (args : Ty.ty list) : Ty.ty = Ty.con (#stamp c, #name c, args)
  val realTy = builtinTy Types.realTycon []
  val charTy = builtinTy Types.charTycon []
  val wordTy = builtinTy Types.wordTycon []
  val intinfTy = builtinTy Types.intinfTycon []
  fun suspOf (v : Ty.ty) : Ty.ty = builtinTy Types.suspTycon [v]
  fun refOf (s : Ty.ty) : Ty.ty = builtinTy Types.refTycon [s]
  fun arrayOf (s : Ty.ty) : Ty.ty = builtinTy Types.arrayTycon [s]
  val i2 = Ty.tuple [Ty.int, Ty.int]
  val n2 = Ty.tuple [intinfTy, intinfTy]
  val r2 = Ty.tuple [realTy, realTy]
  val s2 = Ty.tuple [Ty.string, Ty.string]
  (* an IOError's payload: its text, its code, its file and its handle *)
  val ioPayload = Ty.tuple [Ty.string, Ty.int, Ty.string, Ty.int]

  (* the same type, the same node: where Core to Mid asks whether two of
     its types are one, not whether they differ in the names of their
     foralls' variables alone (sameTy) *)
  fun same (a : Ty.ty, b : Ty.ty) : bool = Ty.id a = Ty.id b

  (* ---- Bindings ---- *)

  datatype rep =
      Value of M.atom      (* the value *)
    | Lazy of M.atom       (* a suspension of the value *)
    | Cell of M.atom       (* a cell holding the suspension: a letrec's value, while the letrec is made *)
    | Erased               (* the state token *)
    | Partial of M.atom * Ty.ty list
                           (* a polymorphic function at its first types, the rest the binding's own *)

  (* a variable: how Mid holds it, its Core type, and how many type
     variables its Mid binding abstracts over *)
  type binding = {rep : rep, ty : ty, arity : int}

  type env = {vals : binding StringMap.map, tyvars : Ty.ty StringMap.map}

  (* a newtype is erased, but one that reaches itself through newtypes,
     which System F cannot say (D2), is a box: a datatype of one
     constructor, whose field is the evaluated value it wraps *)
  (* a newtype erased (NewT), a box (BoxT), or a box made transparent
     (ClearT): its values its field's, through unsafe_cast alone *)
  datatype shape = DataT of (string * ty list) list | NewT of ty | BoxT of string * ty | ClearT of string * ty | Builtin
  (* a type constructor: its name in Mid and its stamp, where it is a
     datatype of Mid's *)
  type tycon = {name : string, stamp : int, params : (string * kind) list, shape : shape}

  (* what is done with a value: the Core type it is wanted at, whether the
     continuation may be copied into each branch, and the Mid it makes of an
     atom of that type *)
  type cont = {dup : bool, tail : bool, want : ty, k : M.atom -> M.exp}

  fun member (x, xs) = List.exists (fn y => y = x) xs

  (* an atom by its stamp, for a message *)
  fun atomName (a : M.atom) : string =
    case a of
      M.Var (x, _) => "v" ^ Int.toString x
    | M.Global (x, _) => "g" ^ Int.toString x
    | _ => "a constant"

  (* the type arguments of a use, each a value's type: at lint level 2 one
     with susp at its head is a breach (M10b) *)
  fun typeArgs (use : string, ts : Ty.ty list) : Ty.ty list =
    (if !checking then
       case List.find isSuspType ts of
         SOME t => raise Breach ("a use of " ^ use ^ " is given the type argument " ^ Ty.toString t
                                 ^ ", a suspension's, where a type variable stands for a value (D4)")
       | NONE => ()
     else ();
     ts)

  (* a variable or a global used at the types ts as well *)
  fun withTypes (a : M.atom, ts : Ty.ty list) : M.atom =
    case a of
      M.Var (x, us) => M.Var (x, us @ ts)
    | M.Global (x, us) => M.Global (x, us @ ts)
    | _ => raise Fail "CoreToMid: types given to a constant"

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
     as its interface says; each value of the top level of the program,
     its own, an import or one of the prelude's shared, is the global whose
     stamp global gives it *)
  fun compile ({fault : fault option, imports : (string * abi) list option, makesShared : bool,
                newtypes : (string * layout) list, global : string -> int}, prog : program)
              : {program : M.program, abi : (string * abi) list, boxed : (string * layout) list} =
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
      (* each type constructor of the program, a datatype of Mid's taking a
         stamp of its own in the order the program declares them, but Bool,
         Mid's bool, and an erased newtype *)
      fun freshTycon () = #stamp (Types.freshTycon ("", 0, true))
      val () =
        List.app (fn Data ("Bool", [], cons) =>
                       tycons := StringMap.insert (!tycons, "Bool", {name = "bool", stamp = #stamp Types.boolTycon, params = [],
                                                                     shape = DataT cons})
                   | Data (t, ps, cons) =>
                       tycons := StringMap.insert (!tycons, t, {name = midName t, stamp = freshTycon (), params = ps, shape = DataT cons})
                   | Newtype (t, ps, c, field) =>
                       tycons := StringMap.insert (!tycons, t, {name = if boxedNewtype t then midName t else t,
                                                              stamp = if boxedNewtype t then freshTycon () else 0, params = ps,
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

      (* what Core to Mid makes is numbered in one sequence: each variable,
         label, global and type variable, and a type lambda applied where it
         is written, whose label (`lambda vN`) takes its number *)
      val counter = ref 0
      fun tick () = (counter := !counter + 1; !counter)
      fun freshVar () : M.var = (ignore (tick ()); Stamp.fresh ())
      fun freshTyvar () : int = (ignore (tick ()); Stamp.fresh ())
      fun freshLabel () : M.label = (ignore (tick ()); Stamp.fresh ())
      fun var (x : M.var) : M.atom = M.Var (x, [])

      (* ---- Types ---- *)

      (* the type variable of each name a forall's variable is given in
         Mid ('q and its name in Core): one for each name, in the program *)
      val forallVars : int StringMap.map ref = ref StringMap.empty
      fun forallVar (a : string) : int =
        let val n = String.translate (fn ch => if Char.isAlphaNum ch orelse ch = #"_" then String.str ch else "_") a
        in
          case StringMap.find (!forallVars, n) of
            SOME v => v
          | NONE => let val v = Stamp.fresh () in forallVars := StringMap.insert (!forallVars, n, v); v end
        end

      (* the Mid type of a value of t *)
      fun valTy (env : env) (t : ty) : Ty.ty =
        case stripEval t of
          TVar a => (case StringMap.find (#tyvars env, a) of
                       SOME m => m
                     | NONE => raise Fail ("CoreToMid: the type variable " ^ a ^ " is not bound"))
        | TCon "Int" => Ty.int
        | TCon "Char" => Ty.int
        | TCon "Double" => realTy
        | TCon "Float" => realTy
        | TCon "Str" => Ty.string
        | TCon "Exn" => Ty.exn
        | TCon "World" => Ty.unit
        | TCon "Integer" => intinfTy
        | TCon "Word" => wordTy
        | TCon "Word64" => Ty.word64
        | TFun (p, r) => let val p' = slotTy env p in Ty.arrow (p', valTy env r) end
        | TUTuple ts =>
            (case List.filter (not o isWorld) ts of
               [] => Ty.unit
             | [c] => slotTy env c
             | cs => Ty.tuple (List.map (slotTy env) cs))
        | TForall _ => let val (ms, env', body) = forallOf (env, t) in Ty.forall (ms, valTy env' body) end
        | t =>
            case spine t of
              (* `->` given fewer than two types: Mid's lazy arrow as a type
                 name, `(~>)`, given the types it is given as every type
                 name is, which given both is `a susp -> b`, as TFun's is
                 (rulings 60 and 65); its argument the value's type, the
                 name adding the suspension. Given both, the function type
                 itself. *)
              (TCon "->", []) => Ty.lazyArrowName []
            | (TCon "->", [a]) => Ty.lazyArrowName [valTy env a]
            | (TCon "->", [a, r]) => valTy env (TFun (a, r))
            | (TCon "->", _) => raise Fail "CoreToMid: the function type's constructor given more than two types"
            | (TCon "Ref", [a]) => refOf (slotTy env a)
            | (TCon "Arr", [a]) => arrayOf (slotTy env a)
            | (TCon c, args) =>
                (case tyconInfo c of
                   SOME {shape = NewT field, params, ...} => valTy env (hd (instFields (params, args, [field])))
                 | SOME {name, stamp, ...} => Ty.con (stamp, name, List.map (valTy env) args)
                 | NONE => raise Fail ("CoreToMid: no type " ^ c))
            | (TVar m, args) => let val xs = List.map (valTy env) args in Ty.app (valTy env (TVar m), xs) end
            | _ => raise Fail ("CoreToMid: the type " ^ CoreText.showTy t)

      (* the variables a forall binds, each the one of its name in Core
         (forallVar), the environment that binds them, and the type under
         them *)
      and forallOf (env : env, t : ty) : int list * env * ty =
        let
          fun go (TForall (a, _, b), env, ms) =
                let val m = forallVar a
                in go (b, {vals = #vals env, tyvars = StringMap.insert (#tyvars env, a, Ty.gen m)}, m :: ms) end
            | go (b, env, ms) = (List.rev ms, env, b)
        in go (stripEval t, env, []) end

      (* the Mid type of a slot of t: the value where t is evaluated or
         unlifted, a suspension of it where t is lazy; a lazy slot of a forall
         holds a suspension at every type, the forall outside. A suspension's
         type may have a forall in it: a function of a polytype's argument
         held lazily, a rank-2 method in its dictionary among them (Mid is
         impredicative, D1 of the mid-proposals roadmap) *)
      and slotTy (env : env) (t : ty) : Ty.ty =
        case t of
          TEval u => valTy env u
        | TForall _ => let val (ms, env', body) = forallOf (env, t) in Ty.forall (ms, slotTy env' body) end
        | _ => if isUnlifted t then valTy env t else suspOf (valTy env t)

      (* whether a and b are of the same Mid type, made by write: the same,
         or types that differ in the names of their foralls' variables
         alone, which Mid takes as the same type (Ty.equal) *)
      fun sameTy (write : env -> ty -> Ty.ty) (env : env, a : ty, b : ty) : bool = Ty.equal (write env a, write env b)

      (* the scheme a let gives what a slot of t holds: a forall's, the
         variables it binds the let's own *)
      fun bindTy (env : env) (t : ty) : M.scheme =
        case t of
          TForall _ => let val (ms, env', body) = forallOf (env, t) in (ms, slotTy env' body) end
        | TEval (TForall _) => let val (ms, env', body) = forallOf (env, t) in (ms, valTy env' body) end
        | _ => ([], slotTy env t)

      (* ---- Suspensions, form C's (M9) ---- *)

      (* make the suspension of the code fun (of type unit -> V) *)
      fun makeSusp (V, code : M.atom) : M.rhs = M.Prim ("thunk_make", Ty.arrow (Ty.arrow (Ty.unit, V), suspOf V), [code])
      fun forceSusp (V, s : M.atom) : M.rhs =
        case fault of
          SOME ThunkInSlot => M.Atom s
        | SOME ForceBehindCast => M.Prim ("unsafe_cast", Ty.arrow (suspOf V, V), [s])
        | _ => M.Prim ("thunk_force", Ty.arrow (suspOf V, V), [s])
      fun valueToSusp (V, a : M.atom) : M.rhs = M.Prim ("unsafe_cast", Ty.arrow (V, suspOf V), [a])
      (* the code of a suspension: what it does first, and with its value *)
      fun thunkEntry (body : M.exp) : M.exp =
        M.Let (freshVar (), ([], Ty.unit), M.Prim ("thunk_blackhole", Ty.arrow (Ty.unit, Ty.unit), [M.Unit]), body)
      fun thunkExit (V, a : M.atom) : M.exp =
        M.Let (freshVar (), ([], Ty.unit), M.Prim ("thunk_self_update", Ty.arrow (V, Ty.unit), [a]), M.Return (M.Atom a))

      (* ---- Mid helpers ---- *)

      fun letvs (s : M.scheme, rhs : M.rhs, body : M.atom -> M.exp) : M.exp =
        let val v = freshVar () in M.Let (v, s, rhs, body (var v)) end
      fun letv (t : Ty.ty, rhs : M.rhs, body : M.atom -> M.exp) : M.exp = letvs (([], t), rhs, body)

      (* the families of primitives a program names (CorePrimFamily), whose
         Mid it has once *)
      val familiesUsed : string list ref = ref []

      (* the globals of the prelude and of the families the program names,
         each by its name: one of the prelude's shared the global global
         gives, another a stamp of its own *)
      val preludeStamps : int StringMap.map ref = ref StringMap.empty
      fun preludeGlobal (n : string) : M.atom =
        case StringMap.find (!preludeStamps, n) of
          SOME s => M.Global (s, [])
        | NONE =>
            let val s = if member (n, shared) then global n else Stamp.fresh ()
            in preludeStamps := StringMap.insert (!preludeStamps, n, s); M.Global (s, []) end

      (* Integer's literals, IntInf.int in Mid (M31, D20's D): each a global,
         made once, from an Int where it fits Mid's and otherwise from its
         sign and the bytes of its magnitude, the least significant first *)
      val integerLits : (IntInf.int * M.var) list ref = ref []
      fun integerGlobal i =
        case List.find (fn (j, _) => j = i) (!integerLits) of
          SOME (_, g) => g
        | NONE => let val g = (ignore (tick ()); Stamp.fresh ()) in integerLits := (i, g) :: !integerLits; g end
      fun integerDef (i, g) =
        let
          val bound = IntInf.pow (2, 62)
          fun bytes n = if n = 0 then [] else Char.chr (IntInf.toInt (IntInf.mod (n, 256))) :: bytes (IntInf.div (n, 256))
          val rhs =
            if IntInf.<= (IntInf.~ bound, i) andalso IntInf.< (i, bound) then
              M.Prim ("intinf_from_int", Ty.arrow (Ty.int, intinfTy), [M.Const (Literal.CInt i, Ty.int)])
            else
              M.Prim ("intinf_make", Ty.arrow (Ty.tuple [Ty.bool, Ty.string], intinfTy),
                      [M.Con0 (if IntInf.< (i, 0) then 1 else 0, Ty.bool),
                       M.Const (Literal.CString (String.implode (bytes (IntInf.abs i))), Ty.string)])
        in M.Val (g, ([], intinfTy), M.Return rhs) end

      (* A real's text, which Mid takes as a real (a `.` or an `E`) and a
         VM's strtod reads back to it: a finite value as its 17 digits, at
         most 24 characters; an infinity, which has no digits and which
         Real.fmt writes as `inf`, as 1E400, past the largest double, as the
         desugarer writes one (HsDesugarEnv.coreText) *)
      fun realText v =
        if Real.isFinite v then Real.fmt (StringCvt.SCI (SOME 16)) v
        else if Real.signBit v then "~1E400" else "1E400"
      (* a number's text as Mid's text takes it: a real where it has a `.`
         or an `E`, and an int where not *)
      fun number (s : string) : M.atom =
        if CharVector.exists (fn c => c = #"." orelse c = #"E" orelse c = #"e") s then M.Const (Literal.CReal s, realTy)
        else
          case IntInf.fromString s of
            SOME i => M.Const (Literal.CInt i, Ty.int)
          | NONE => raise Fail ("CoreToMid: the number " ^ s)
      (* A Double's literal is its text as it is (the nearest double, as
         Core's interpreter reads it) where it is no longer than 24
         characters, the most its value's text takes, and else its value's
         text, so that no literal's digits pass what bytecode holds of a
         real's text (64 characters, the VMs' loader); a Float's its value,
         rounded to binary32 *)
      fun constAtom l : M.atom =
        case l of
          LInt i => M.Const (Literal.CInt i, Ty.int)
        | LChar c => M.Const (Literal.CInt (IntInf.fromInt c), Ty.int)
        | LDouble s =>
            let val written = String.translate (fn #"-" => "~" | #"e" => "E" | #"+" => "" | c => String.str c) s
            in number (if size written <= 24 then written else realText (valOf (Real.fromString s))) end
        | LFloat s => number (realText (Real32.toLarge (valOf (Real32.fromString s))))
        | LStr s => M.Const (Literal.CString s, Ty.string)
        | LInteger i => M.Global (integerGlobal i, [])
      fun intAtom (i : int) : M.atom = M.Const (Literal.CInt (IntInf.fromInt i), Ty.int)
      fun strAtom (s : string) : M.atom = M.Const (Literal.CString s, Ty.string)

      fun raiseBuiltin k = letv (Ty.exnCon, M.BuiltinExn k, fn c =>
                             letv (Ty.exn, M.MkExn (c, M.Unit), fn e => M.Raise e))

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
            let val env' = List.foldl (fn (TyBinder (a, _), env) => bindTyvar (env, a, Ty.any)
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
                      val envT = List.foldl (fn (a, env) => bindTyvar (env, a, Ty.any)) env' ts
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
      fun readCell (env, t, c : M.atom, k) =
        let val S = slotTy env (stripEval t)
        in letv (S, M.Prim ("ref_get", Ty.arrow (refOf S, S), [c]), k) end

      (* the value of atom a, evaluated, and its Core type *)
      fun atomValue (env : env, a : atom, k : M.atom * ty -> M.exp) : M.exp =
        case a of
          Lit l => k (constAtom l, litTy' l)
        | Var x =>
            let val {rep, ty, arity} = lookup (env, x)
                val () = if arity > 0 then unlowered ("the polymorphic " ^ x ^ " used at no type") else ()
                val V = valTy env ty
            in
              case rep of
                Value v => k (v, ty)
              | Lazy s => letv (V, forceSusp (V, s), fn v => k (v, stripEval ty))
              | Cell c => readCell (env, ty, c, fn s => letv (V, forceSusp (V, s), fn v => k (v, stripEval ty)))
              | Erased => k (M.Unit, ty)
              | Partial _ => unlowered ("the polymorphic " ^ x ^ " used at no type")
            end

      (* atom a in a slot of type p: its value where p is evaluated or
         unlifted, a suspension where p is lazy *)
      fun atomSlot (env : env, a : atom, p : ty, k : M.atom -> M.exp) : M.exp =
        if isWorld p then k M.Unit
        else if (case (a, stripEval p) of (Var _, TForall _) => true | _ => false) then
          polySlot (env, case a of Var x => x | _ => "", p, k)
        else if isEval p orelse isUnlifted p then atomValue (env, a, fn (v, _) => k v)
        else
          let val V = valTy env p
          in
            case a of
              Lit l => letv (slotTy env p, valueToSusp (V, constAtom l), k)
            | Var x =>
                let val {rep, ty, arity} = lookup (env, x)
                    val () = if arity > 0 then unlowered ("the polymorphic " ^ x ^ " given as a value") else ()
                in
                  case rep of
                    Lazy s => k s
                  | Value v => letv (slotTy env p, valueToSusp (V, v), k)
                  | Cell c => readCell (env, ty, c, k)
                  | Erased => k M.Unit
                  | Partial _ => unlowered ("the polymorphic " ^ x ^ " given as a value")
                end
          end

      (* the polymorphic x in a slot of a forall: as it is where it is held
         as the slot holds it, and otherwise a suspension at every type of
         the slot's variables *)
      and polySlot (env : env, x : string, p : ty, k : M.atom -> M.exp) : M.exp =
        let
          val {rep, arity, ...} = lookup (env, x)
          val (ms, env', body) = forallOf (env, p)
          val vars = List.map Ty.gen ms
          fun at (v, pre) = withTypes (v, typeArgs (x, pre @ vars))
          fun suspended inst =
            let val V = valTy env' body
            in letvs ((ms, suspOf V), valueToSusp (V, inst), k) end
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

      fun atomSlots (env, atoms, ps, k : M.atom list -> M.exp) : M.exp =
        let
          fun go ([], [], acc) = k (List.rev acc)
            | go (a :: rest, p :: ps, acc) = atomSlot (env, a, p, fn s => go (rest, ps, s :: acc))
            | go _ = raise Fail "CoreToMid: atoms and their slots differ in number"
        in go (atoms, ps, []) end

      (* ---- Continuations ---- *)

      (* a continuation that returns what it is given, as it is (tail): a
         call given to it is a tail call, `Return (App ...)`, which Mid
         makes a tail call at every level, -O0 among them *)
      fun returning t : cont = {dup = true, tail = true, want = stripEval t, k = fn a => M.Return (M.Atom a)}

      (* a value of type from, where the continuation wants its type: an
         evaluated component of an unboxed tuple cast into its lazy slot *)
      fun deliver (env : env, c : cont, a : M.atom, from : ty) : M.exp =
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
                      else letv (slotTy env f, M.Select (i, a), conv)
                    end
                  fun go (_, [], acc) =
                        (case List.rev acc of
                           [x] => #k c x
                         | xs => letv (valTy env to, M.Tuple xs, #k c))
                    | go (i, p :: rest, acc) = comp (i, p, fn x => go (i + 1, rest, x :: acc))
                in go (0, pairs, []) end
            | (TFun (p, r), TFun (_, r')) =>
                (* a function whose result is more evaluated than wanted, as
                   CoreLint lets it be: a function around it *)
                let
                  val w = freshVar ()
                  val x = freshVar ()
                  val body = letv (valTy env r, M.App (a, [var x]), fn y => deliver (env, returning r', y, r))
                  val f = {name = w, label = SOME "fn", place = NONE, tyvars = [], params = [(x, slotTy env p)], result = valTy env r',
                           body = body}
                in M.Fun ([f], #k c (var w)) end
            | _ => raise Fail ("CoreToMid: a value of " ^ Ty.toString (valTy env from) ^ " where "
                               ^ Ty.toString (valTy env to) ^ " is wanted")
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
      fun polyValue (env : env, x : string, c : cont) : M.exp option =
        let
          val {rep, ty, ...} = lookup (env, x)
          fun peel (TForall (a, _, w), env, tvs) =
                let val m = freshTyvar () in peel (stripEval w, bindTyvar (env, a, Ty.gen m), m :: tvs) end
            | peel (w, env, tvs) = (env, w, List.rev tvs)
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
                val unitParam = freshVar ()
                val body = letv (V, forceSusp (V, withTypes (s, typeArgs (atomName s, List.map Ty.gen tvsC))),
                                 fn a => M.Return (M.Atom a))
                val f = {name = code, label = SOME x, place = NONE, tyvars = tvsC, params = [(unitParam, Ty.unit)], result = V, body = body}
                val call = M.App (withTypes (var code, typeArgs (atomName (var code), List.map Ty.gen tvsL)), [M.Unit])
                val scheme = (tvsL, valTy envL wantL)
              in
                SOME (M.Fun ([f], M.Let (v, scheme, call, deliver (env, c, var v, ty))))
              end
          | _ => NONE
        end

      (* f, given a continuation it may copy into each branch *)
      fun branching (env : env, c : cont, f : cont -> M.exp) : M.exp =
        if #dup c then f c
        else
          let
            val j = freshLabel ()
            val v = freshVar ()
            val T = valTy env (#want c)
            val body = #k c (var v)
          in
            M.Join (j, [(v, T)], body, f {dup = true, tail = false, want = #want c, k = fn a => M.Jump (j, [a])})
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

      (* e, of the polytype t and no lambda (RankNTypes: a newtype's field a
         cast takes out; a method of a dictionary, GND's or DerivingVia's,
         which simplification may float to the top level), as a lambda of
         the forall's types, e at them; NONE where t is no forall *)
      fun atForalls (t, e) =
        let
          fun binders (TForall (b, kd, w), acc) =
                let val a = b ^ "'v" ^ Int.toString (tick ())
                in binders (stripEval (substTy ([(b, TVar a)], w)), (a, kd) :: acc) end
            | binders (_, acc) = List.rev acc
        in
          case binders (stripEval t, []) of
            [] => NONE
          | bs => SOME (Lam (List.map TyBinder bs, App (e, List.map (fn (a, _) => TyArg (TVar a)) bs)))
        end
      fun factsNow () =
        case !current of
          (_, SOME f) => f
        | (e, NONE) => let val f = factsOf e in current := (e, SOME f); f end
      (* the stamps of the globals, once they are made (the program's genv):
         a local a let makes another name of one is held as the global is *)
      val globalMid : unit IntMap.map ref = ref IntMap.empty
      fun isGlobalMid (a : M.atom) : bool =
        case a of
          M.Global (g, _) => isSome (IntMap.find (!globalMid, g))
        | _ => false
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

      fun exp (env : env, e : exp, c : cont) : M.exp =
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
            in M.Fun ([def], deliver (env, c, var name, #want c)) end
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
                              fn [] => #k c M.Unit
                               | [x] => #k c x
                               | xs => letv (valTy env (#want c), M.Tuple xs, #k c))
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
              fun asIs () = exp (env, e, {dup = #dup c, tail = #tail c, want = from, k = #k c})
              fun unsafeCast () =
                if same (valTy env from, valTy env t) then asIs ()
                else
                  exp (env, e, {dup = false, tail = false, want = from,
                                k = fn v => letv (valTy env t, M.Prim ("unsafe_cast", Ty.arrow (valTy env from, valTy env t), [v]),
                                                  fn u => deliver (env, c, u, t))})
              fun transparent n = case tyconInfo n of SOME {shape = BoxT _, ...} => false | _ => true
            in
              case (unfoldsTo (t, from), unfoldsTo (from, t)) of
                (SOME Box, NONE) =>
                  (* into a box: the value, boxed *)
                  exp (env, e, {dup = false, tail = false, want = from,
                                k = fn v => letv (valTy env t, M.Con (0, valTy env t, v), fn b => deliver (env, c, b, t))})
              | (NONE, SOME Box) =>
                  exp (env, e, {dup = false, tail = false, want = from,
                                k = fn v => letv (valTy env t, M.Decon (0, valTy env from, v), fn u => deliver (env, c, u, t))})
              | (SOME Bare, NONE) => asIs ()
              | (NONE, SOME Bare) => asIs ()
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
                     in
                       applyArgs (withTypes (fv, typeArgs (atomName fv, List.map (valTy env) ts)),
                                  applyTy (stripEval fty, List.map TyArg ts), rest, c)
                     end
                 | t => raise Fail ("CoreToMid: " ^ CoreText.showTy t ^ " given a type"))
            | applyArgs (fv, fty, ValArg a :: rest, c) =
                (case stripEval fty of
                   TFun (p, r) =>
                     atomSlot (env, a, p, fn av =>
                       if null rest andalso #tail c andalso same (valTy env r, valTy env (#want c))
                       then M.Return (M.App (fv, [av]))
                       else letv (valTy env r, M.App (fv, [av]), fn rv => applyArgs (rv, r, rest, c)))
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
                        Value v => applyArgs (withTypes (v, inst), fty, vals, c)
                      | Lazy s => letv (V, forceSusp (V, withTypes (s, inst)), fn fv => applyArgs (fv, stripEval fty, vals, c))
                      | Partial (v, pre) => applyArgs (withTypes (v, typeArgs (x, pre @ args)), fty, vals, c)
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
                let val x = "lambda v" ^ Int.toString (tick ())
                in polyBind (env, x, typeOf env f, f, fn env' => app (env', Atom (Var x), args, c)) end
          | _ =>
              (* an expression of a polytype, applied to types first (M26) *)
              exp (env, f, {dup = false, tail = false, want = stripEval (typeOf env f),
                            k = fn fv => applyArgs (fv, stripEval (typeOf env f), args, c)})
        end

      (* the Mid function of a lambda of binders bs and body body, wanted at
         type want, named name (fresh where NONE) with label: the function
         and its name. Type binders come first, each a type variable of the
         function; a lambda of several value binders is curried, each
         function returning the next *)
      and fundef (env : env, name : M.var option, label : string, bs : binder list, body : exp, want : ty) : M.fundef * M.var =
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
                     in tyPrefix (rest, bindTyvar (env, a, Ty.gen m), substTy ([(b, TVar a)], w), m :: tvs) end
                 | _ => raise Fail "CoreToMid: a type binder where no forall is wanted")
            | tyPrefix (rest, env, want, tvs) = (rest, env, want, List.rev tvs)
          val (bs, env', want', tvs) = tyPrefix (bs, env, stripEval want, [])
        in
          case bs of
            ValBinder (x, t) :: rest =>
              (case stripEval want' of
                 TFun (_, r) =>
                   let
                     val p = freshVar ()
                     val env'' = bindVal (env', x, slotBinding (t, var p))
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
                             in M.Fun ([def], M.Return (M.Atom (var inner))) end
                   in
                     ({name = name, label = SOME label, place = NONE, tyvars = tvs, params = [(p, slotTy env'' t)], result = valTy env'' r,
                       body = code},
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
      and polyResult (env : env, label : string, tbs : binder list, body : exp, want : ty) : M.exp =
        let
          fun peel (TyBinder (a, _) :: rest, env, want, tvs) =
                (case stripEval want of
                   TForall (b, _, w) =>
                     let val m = freshTyvar () in peel (rest, bindTyvar (env, a, Ty.gen m), substTy ([(b, TVar a)], w), m :: tvs) end
                 | _ => raise Fail "CoreToMid: a type binder where no forall is wanted")
            | peel (_, env, want, tvs) = (env, want, List.rev tvs)
          val (envC, wantC, tvsC) = peel (tbs, env, want, [])
          val (envL, wantL, tvsL) = peel (tbs, env, want, [])
          val code = freshVar ()
          val v = freshVar ()
          val unitParam = freshVar ()
          val VC = valTy envC wantC
          val f = {name = code, label = SOME label, place = NONE, tyvars = tvsC, params = [(unitParam, Ty.unit)], result = VC,
                   body = exp (envC, body, returning wantC)}
          val call = M.App (withTypes (var code, typeArgs (atomName (var code), List.map Ty.gen tvsL)), [M.Unit])
        in
          M.Fun ([f], M.Let (v, (tvsL, valTy envL wantL), call, M.Return (M.Atom (var v))))
        end

      (* let x : t = rhs, then k in the environment with x *)
      and bind (env : env, x : string, t : ty, rhs : exp, k : env -> M.exp) : M.exp =
        case (t, rhs) of
          (TForall _, _) => polyBind (env, x, t, rhs, k)
        | (_, Lam (bs, body)) =>
            if List.exists (fn ValBinder _ => true | _ => false) bs then
              let val (def, name) = fundef (env, NONE, x, bs, body, t)
              in M.Fun ([def], k (bindVal (env, x, {rep = Value (var name), ty = t, arity = 0}))) end
            else thunk (env, x, t, rhs, k)
        | (_, Atom (Var y)) => let val b = lookup (env, y) in k (bindVal (env, x, {rep = #rep b, ty = t, arity = #arity b})) end
        | (_, Atom (Lit l)) => k (bindVal (env, x, {rep = Value (constAtom l), ty = t, arity = 0}))
        | (_, Con (c, tys, atoms)) => con (env, c, tys, atoms, fn (a, _) => k (bindVal (env, x, {rep = Value a, ty = t, arity = 0})))
        | (_, Cast (e, _)) =>
            (* a cast erased: e bound at its own type, a lambda a function
               of it, and x given the cast's *)
            let val te = stripEval (typeOf env e)
            in
              if same (valTy env te, valTy env t) then
                bind (env, x, te, e, fn env' => let val b = lookup (env', x)
                                                in k (bindVal (env', x, {rep = #rep b, ty = t, arity = #arity b})) end)
              else thunk (env, x, t, rhs, k)
            end
        | _ => thunk (env, x, t, rhs, k)

      (* a suspension of rhs, of type t, bound to x *)
      and thunk (env, x, t, rhs, k) =
        let
          val (def, code) = thunkCode (env, x, t, rhs, [])
          val V = valTy env t
          val s = freshVar ()
          val rest = k (bindVal (env, x, {rep = Lazy (var s), ty = t, arity = 0}))
          val marked = markSelector (env, x, rhs, var s, V, rest)
        in
          M.Fun ([def], M.Let (s, ([], suspOf V), makeSusp (V, var code), marked))
        end

      (* rest, after the suspension s (of type V susp) of x, whose code is
         rhs, is marked a selector for the collector, where rhs selects a
         field of a variable p by its shape (D17's C): p a local that the
         code captures -- not a global, not a letrec's cell -- of one type,
         whose value the program may evaluate elsewhere, so not a suspension
         a let made that this code alone names; and x not a selector the
         desugaring marked already, nor one nothing names *)
      and markSelector (env, x, rhs, s : M.atom, V, rest : M.exp) : M.exp =
        case (if !selectorShapes then selected rhs else NONE) of
          NONE => rest
        | SOME (p, i) =>
            let
              val {rep, ty = pty, arity} = lookup (env, p)
              val local_ = case rep of
                             Lazy a => not (isGlobalMid a)
                           | Value a => not (isGlobalMid a)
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
                  M.Let (freshVar (), ([], Ty.unit),
                         M.Prim ("thunk_selector", Ty.arrow (Ty.tuple [suspOf V, slotTy env (stripEval pty), Ty.int], Ty.unit),
                                 [s, tp, intAtom i]),
                         rest))
            end

      (* the code of a suspension of rhs, of type t: a function of unit *)
      and thunkCode (env, label, t, rhs, tyvars : int list) : M.fundef * M.var =
        let
          val code = freshVar ()
          val V = valTy env t
          val body = thunkEntry (exp (env, rhs, {dup = true, tail = false, want = stripEval t, k = fn a => thunkExit (V, a)}))
          val unitParam = freshVar ()
        in
          ({name = code, label = SOME label, place = NONE, tyvars = tyvars, params = [(unitParam, Ty.unit)], result = V, body = body}, code)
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
                in M.Fun ([def], k (bindVal (env, x, {rep = Value (var name), ty = t, arity = n}))) end
              else if n <> tyBinders then raise Fail "CoreToMid: type binders apart"
              else
                let
                  (* a polymorphic suspension: its code abstracts the type variables *)
                  fun peel (TyBinder (a, _) :: rest, env, want, tvs) =
                        (case stripEval want of
                           TForall (b, _, w) =>
                             let val m = freshTyvar ()
                             in peel (rest, bindTyvar (env, a, Ty.gen m), substTy ([(b, TVar a)], w), m :: tvs) end
                         | _ => raise Fail "CoreToMid: no forall")
                    | peel (_, env, want, tvs) = (env, want, List.rev tvs)
                  val (env', t', tvs) = peel (bs, env, t, [])
                  val (def, code) = thunkCode (env', x, t', body, tvs)
                  val V = valTy env' t'
                  val s = freshVar ()
                  val susp = makeSusp (V, M.Var (code, List.map Ty.gen tvs))
                in
                  M.Fun ([def], M.Let (s, (tvs, suspOf V), susp, k (bindVal (env, x, {rep = Lazy (var s), ty = t, arity = n}))))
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
            (* any other expression of a polytype (RankNTypes, M26): a
               polymorphic suspension, as a type lambda's above *)
            (case atForalls (t, rhs) of
               SOME lam => polyBind (env, x, t, lam, k)
             | NONE => unlowered ("the polymorphic " ^ x ^ ", bound to what is no type lambda"))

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
                                             bindVal (env, x, {rep = Value (var n), ty = t,
                                                               arity = length (List.filter (fn TyBinder _ => true | _ => false) lbs)})
                                           | (_, _, env) => env)
                                          env (funs, names)
          fun group env =
            ListPair.map (fn ((x, t, Lam (lbs, body)), (_, n)) => #1 (fundef (env, SOME n, x, lbs, body, t))
                           | _ => raise Fail "CoreToMid: no lambda")
                         (funs, names)
          fun withFuns (env, rest : env -> M.exp) : M.exp =
            if null funs then rest env else let val fs = group env in M.Fun (fs, rest env) end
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
                      letv (Ty.any, M.Prim ("unsafe_cast", Ty.arrow (Ty.unit, Ty.any), [M.Unit]), fn a =>
                        letv (S, M.Prim ("unsafe_cast", Ty.arrow (Ty.any, S), [a]), fn p =>
                          letv (refOf S, M.Prim ("ref_new", Ty.arrow (S, refOf S), [p]), fn c =>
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
                          val (def, code) = thunkCode (codeEnv, x, t, rhs, [])
                          val V = valTy cellEnv t
                          val s = freshVar ()
                        in
                          M.Fun ([def], M.Let (s, ([], suspOf V), makeSusp (V, var code), susps (rest, (x, t, c, var s) :: acc)))
                        end
                  and sets made =
                    let
                      fun go [] = k (funEnv (List.foldl (fn ((x, t, _, s), env) => bindVal (env, x, {rep = Lazy s, ty = t, arity = 0}))
                                                        env made))
                        | go ((_, t, c, s) :: rest) =
                            let val S = slotTy cellEnv t
                            in letv (Ty.unit, M.Prim ("ref_set", Ty.arrow (Ty.tuple [refOf S, S], Ty.unit), [c, s]), fn _ => go rest) end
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

      and dispatch (env, v : M.atom, st, alts, c) =
        let
          fun default () =
            case List.find (fn AltDefault _ => true | _ => false) alts of
              SOME (AltDefault rhs) => SOME rhs
            | _ => NONE
          fun bindFields (env, xs, fs, field : int -> (M.atom -> M.exp) -> M.exp, k : env -> M.exp) : M.exp =
            let
              fun go (_, [], [], env) = k env
                | go (i, x :: xs, f :: fs, env) =
                    if x = "_" then go (i + 1, xs, fs, env)
                    (* the state token, erased, which typeOf still reads *)
                    else if isWorld f then go (i + 1, xs, fs, bindVal (env, x, slotBinding (f, M.Unit)))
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
                       if isWorld (List.nth (ts, i)) then k M.Unit
                       else if length kept = 1 then k v
                       else letv (slotTy env (List.nth (ts, i)), M.Select (index i, v), k)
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
                    branching (env, c, fn c =>
                      let val yes = exp (env, rhsOf "True", c)
                      in M.If (v, yes, exp (env, rhsOf "False", c)) end)
                  end
              | ((TCon tc, args), _) =>
                  (case tyconInfo tc of
                     SOME {shape = DataT cs, params, ...} =>
                       let
                         val T = valTy env st
                         fun conBranch (env, k, ts, xs, rhs, c) =
                           let
                             val {tag, fields, ...} = conInfo k
                             (* M25: an existential constructor's hidden types are Mid's any here *)
                             val exs = existentials (params, fields)
                             val env = List.foldl (fn (a, env) => bindTyvar (env, a, Ty.any)) env ts
                             val fs = instFields (params @ exs, args @ List.map TVar ts, fields)
                             val n = length fs
                             fun withArg body =
                               case n of
                                 0 => body (fn _ => fn k => k M.Unit)
                               | 1 => letvs (bindTy env (hd fs), M.Decon (tag, T, v), fn a => body (fn _ => fn k => k a))
                               | _ => letv (Ty.tuple (List.map (slotTy env) fs), M.Decon (tag, T, v),
                                            fn p => body (fn i => fn k => letvs (bindTy env (List.nth (fs, i)), M.Select (i, p), k)))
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
                         (* the tag of a constructor of no field, Mid's
                            constant: its arm alone, since Lower, at -O0,
                            would take the constant apart in the others
                            too *)
                         val known = case v of M.Con0 (t, _) => SOME t | _ => NONE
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
                                 val arms = List.map (fn (k, ts, xs, rhs) => (#tag (conInfo k), conBranch (env, k, ts, xs, rhs, c)))
                                                     conAlts
                                 val otherwise =
                                   if exhaustive then NONE
                                   else SOME (case default () of SOME rhs => exp (env, rhs, c) | NONE => raiseBuiltin 0)
                               in M.Case (v, arms, otherwise) end)
                       end
                   | _ =>
                       (case (tc, List.filter (fn AltLit _ => true | _ => false) alts) of
                          (_, []) => (case default () of SOME rhs => exp (env, rhs, c) | NONE => raise Fail "CoreToMid: no alternative")
                        | (_, lits) =>
                            branching (env, c, fn c =>
                              let
                                val eqTy = if tc = "Integer" then n2 else i2
                                fun chain [] = exp (env, valOf (default ()), c)
                                  | chain (AltLit (l, rhs) :: rest) =
                                      letv (Ty.bool, M.Prim ("poly_eq", Ty.arrow (eqTy, Ty.bool), [v, constAtom l]),
                                            fn bv => let val yes = exp (env, rhs, c) in M.If (bv, yes, chain rest) end)
                                  | chain (_ :: rest) = chain rest
                              in chain lits end)))
              | _ => (case default () of SOME rhs => exp (env, rhs, c) | NONE => raise Fail "CoreToMid: no alternative")
        end

      (* ---- Constructors ---- *)

      and con (env, k, tys, atoms, kk : M.atom * ty -> M.exp) : M.exp =
        if not (null (existentials (#params (conInfo k), #fields (conInfo k)))) then conEx (env, k, tys, atoms, kk) else
        let
          val {tycon, tag, params, fields, ...} = conInfo k
          val t = apply (TCon tycon, tys)
          val T = valTy env t
          val fs = instFields (params, tys, fields)
        in
          atomSlots (env, atoms, fs,
                     fn [] => kk (M.Con0 (tag, T), t)
                      | [a] => letv (T, M.Con (tag, T, a), fn v => kk (v, t))
                      | xs => letv (Ty.tuple (List.map (slotTy env) fs), M.Tuple xs,
                                    fn p => letv (T, M.Con (tag, T, p), fn v => kk (v, t))))
        end

      (* M25: an existential constructor's value: its fields of hidden
         types cast to Mid's any, the erased type, as the datatype declares
         them (D12 of the mid-proposals roadmap) *)
      and conEx (env, k, tys, atoms, kk : M.atom * ty -> M.exp) : M.exp =
        let
          val {tycon, tag, params, fields, ...} = conInfo k
          val exs = existentials (params, fields)
          val univ = List.take (tys, length params)
          val t = apply (TCon tycon, univ)
          val T = valTy env t
          val fsActual = instFields (params @ exs, tys, fields)
          val envE = List.foldl (fn ((a, _), env) => bindTyvar (env, a, Ty.any)) env exs
          val fsErased = instFields (params, univ, fields)
          fun hides f = List.exists (fn (a, _) => List.exists (fn b => b = a) (freeTyVars f)) exs
          fun casts ([], [], [], acc) = (fn k => k (List.rev acc))
            | casts (x :: xs, fa :: fas, fe :: fes, acc) =
                if hides fe then
                  (fn k => letv (slotTy envE fe, M.Prim ("unsafe_cast", Ty.arrow (slotTy env fa, slotTy envE fe), [x]),
                                 fn y => casts (xs, fas, fes, y :: acc) k))
                else casts (xs, fas, fes, x :: acc)
            | casts _ = raise Fail "CoreToMid: an existential constructor's fields"
        in
          atomSlots (env, atoms, fsActual,
                     fn xs0 => casts (xs0, fsActual, fsErased, [])
                       (fn [] => kk (M.Con0 (tag, T), t)
                         | [a] => letv (T, M.Con (tag, T, a), fn v => kk (v, t))
                         | xs => letv (Ty.tuple (List.map (slotTy envE) fsErased), M.Tuple xs,
                                       fn p => letv (T, M.Con (tag, T, p), fn v => kk (v, t)))))
        end

      (* ---- Primitives ---- *)

      and prim (env, p, tys, atoms, c) : M.exp =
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
          (* the arguments Core keeps, the state token's dropped; unit where
             none is kept *)
          fun kept xs = ListPair.foldr (fn (x, q, acc) => if isWorld q then acc else x :: acc) [] (xs, ps)
          fun args xs = case kept xs of [] => [M.Unit] | ks => ks
          (* a primitive of Mid of the arguments Core keeps *)
          fun mid (name, ty) =
            atomSlots (env, atoms, ps, fn xs => out (valTy env res, M.Prim (name, ty, args xs)))
          fun midAs (name, ty, resTy) =
            atomSlots (env, atoms, ps, fn xs =>
              letv (resTy, M.Prim (name, ty, args xs), fn r => deliver (env, c, r, res)))
          (* a primitive of Mid whose result the Core primitive does not give:
             it gives World, `()` *)
          fun midDrop (name, ty) =
            atomSlots (env, atoms, ps, fn xs =>
              letv (Ty.bool, M.Prim (name, ty, args xs), fn _ => deliver (env, c, M.Unit, res)))
          fun call f = atomSlots (env, atoms, ps, fn xs => out (valTy env res, M.App (preludeGlobal f, args xs)))
          (* a primitive of Mid whose real result is rounded to binary32 *)
          fun rounded (name, ty) =
            atomSlots (env, atoms, ps, fn xs =>
              letv (realTy, M.Prim (name, ty, args xs), fn r =>
                out (realTy, M.Prim ("real_to_single", Ty.arrow (realTy, realTy), [r]))))
          fun notOf (name, ty) =
            atomSlots (env, atoms, ps, fn xs =>
              letv (Ty.bool, M.Prim (name, ty, xs), fn b =>
                branching (env, c, fn c =>
                  let val yes = deliver (env, c, M.Con0 (0, Ty.bool), res)
                  in M.If (b, yes, deliver (env, c, M.Con0 (1, Ty.bool), res)) end)))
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
                         SOME (if arity = 0 then s
                               else withTypes (s, typeArgs (y, List.tabulate (arity, fn _ => valTy env (TCon "()")))),
                               slotTy env (units t))
                     | _ => NONE)
                | held _ = NONE
            in
              case (atoms, tys) of
                ([x, t, Lit (LInt i), _], [a, b]) =>
                  (case (held (x, a), held (t, b)) of
                     (SOME (xs, xty), SOME (ts, tty)) =>
                       letv (Ty.unit, M.Prim ("thunk_selector", Ty.arrow (Ty.tuple [xty, tty, Ty.int], Ty.unit),
                                              [xs, ts, M.Const (Literal.CInt i, Ty.int)]),
                             fn _ => deliver (env, c, M.Unit, res))
                   | _ => deliver (env, c, M.Unit, res))
              | _ => raise Fail "CoreToMid: sel_mark's atoms"
            end
          fun suffix s = String.extract (p, size s, NONE)
          (* the slot of a primitive's one type *)
          val slot = case tys of [a] => SOME (slotTy env a) | _ => NONE
          fun S () = case slot of SOME s => s | NONE => raise Fail ("CoreToMid: the types of " ^ p)
          fun arrow (a, b) = Ty.arrow (a, b)
          val int = Ty.int
          val bool = Ty.bool
          val string = Ty.string
          val unit = Ty.unit
        in
          case p of
            "int_neg" => mid ("int_neg", arrow (int, int))
          | "int_neg_wrap" => mid ("int_neg_wrap", arrow (int, int))
          | "int_abs_wrap" => mid ("int_abs_wrap", arrow (int, int))
          | "int_notb" => mid ("int_notb", arrow (int, int))
          | "integer_to_int_wrap" => mid ("intinf_to_int_wrap", arrow (intinfTy, int))
          | "int_eq" => mid ("poly_eq", arrow (i2, bool))
          | "int_ne" => notOf ("poly_eq", arrow (i2, bool))
          | "char_eq" => mid ("poly_eq", arrow (i2, bool))
          | "integer_eq" => mid ("poly_eq", arrow (n2, bool))
          | "integer_ne" => notOf ("poly_eq", arrow (n2, bool))
          | "integer_neg" => mid ("intinf_neg", arrow (intinfTy, intinfTy))
          | "integer_from_int" => mid ("intinf_from_int", arrow (int, intinfTy))
          | "integer_to_int" => mid ("intinf_to_int", arrow (intinfTy, int))
          | "char_ne" => notOf ("poly_eq", arrow (i2, bool))
          | "char_ord" => atomSlots (env, atoms, ps, fn [x] => deliver (env, c, x, res) | _ => raise Fail "char_ord")
          | "char_chr" => call "grtChr"
          | "con_tag" => atomSlots (env, atoms, ps, fn [x] => out (int, M.ConTag x) | _ => raise Fail "con_tag")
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
                     fun arm c i = (i, deliver (env, c, M.Con0 (i, T), res))
                   in
                     atomSlots (env, atoms, ps, fn [x] =>
                                                   branching (env, c, fn c =>
                                                     let val arms = List.tabulate (n, arm c)
                                                     in M.Case (x, arms, SOME (raiseBuiltin 0)) end)
                                                 | _ => raise Fail "tag_con")
                   end
               | _ => raise Fail "CoreToMid: tag_con's types")
          | "stable_cast" =>
              (* the value as one of the other type, unchanged: Mid's
                 unsafe_cast between the two values' types *)
              (case tys of
                 [a, b] =>
                   atomSlots (env, atoms, ps, fn [x] =>
                                                 out (valTy env b, M.Prim ("unsafe_cast", arrow (valTy env a, valTy env b), [x]))
                                               | _ => raise Fail "stable_cast")
               | _ => raise Fail "CoreToMid: stable_cast's types")
          | "double_neg" => mid ("real_neg", arrow (realTy, realTy))
          | "double_eq" => mid ("real_eq", arrow (r2, bool))
          | "double_ne" => notOf ("real_eq", arrow (r2, bool))
          | "double_from_int" => mid ("int_to_real", arrow (int, realTy))
          | "double_to_str" => mid ("real_to_string", arrow (realTy, string))
          | "float_to_str" => mid ("real_to_string", arrow (realTy, string))
          | "float_neg" => mid ("real_neg", arrow (realTy, realTy))
          | "float_from_int" => rounded ("int_to_real", arrow (int, realTy))
          | "float_from_double" => mid ("real_to_single", arrow (realTy, realTy))
          | "float_to_double" => atomSlots (env, atoms, ps, fn [x] => deliver (env, c, x, res) | _ => raise Fail "float_to_double")
          | "str_extract" => mid ("string_extract", arrow (Ty.tuple [string, int, int], string))
          | "h_open" => call "grtOpen"
          | "h_close" => midDrop ("file_close", arrow (int, bool))
          | "h_read" => call "grtRead"
          | "h_write" => mid ("file_write", arrow (Ty.tuple [int, string], bool))
          | "h_flush" => midDrop ("file_flush", arrow (int, bool))
          | "h_error" => mid ("file_error", arrow (unit, string))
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
          | "str_size" => mid ("string_size", arrow (string, int))
          | "str_byte" =>
              atomSlots (env, atoms, ps, fn xs =>
                letv (charTy, M.Prim ("string_sub", arrow (Ty.tuple [string, int], charTy), xs), fn ch =>
                  out (int, M.Prim ("char_ord", arrow (charTy, int), [ch]))))
          | "str_concat" => mid ("string_concat", arrow (s2, string))
          | "str_from_char" => call "grtUtf8"
          | "print_str" => midAs ("print", arrow (string, unit), unit)
          | "print_err" => midAs ("print_err", arrow (string, unit), unit)
          | "exit" => midAs ("exit", arrow (int, unit), unit)
          | "ref_new" => midAs ("ref_new", arrow (S (), refOf (S ())), refOf (S ()))
          | "ref_get" => midAs ("ref_get", arrow (refOf (S ()), S ()), S ())
          | "ref_set" => midAs ("ref_set", arrow (Ty.tuple [refOf (S ()), S ()], unit), unit)
          | "real_world" => deliver (env, c, M.Unit, res)
          | "sel_mark" =>
              (case (tys, atoms) of
                 ([TForall _, _], _) => polyMark ()
               | ([_, TForall _], _) => polyMark ()
               | ([a, b], _) => midAs ("thunk_selector", arrow (Ty.tuple [slotTy env a, slotTy env b, int], unit), unit)
               | _ => raise Fail "CoreToMid: sel_mark's types")
          | "raise" => atomSlots (env, atoms, ps, fn [e] => M.Raise e | _ => raise Fail "raise")
          | "raise_io" => atomSlots (env, atoms, ps, fn (e :: _) => M.Raise e | _ => raise Fail "raise_io")
          | "exn_error" =>
              atomSlots (env, atoms, ps, fn [s] => out (Ty.exn, M.MkExn (preludeGlobal "grtErrorCall", s)) | _ => raise Fail "exn_error")
          | "exn_io" =>
              atomSlots (env, atoms, ps, fn [s] =>
                letv (ioPayload, M.Tuple [s, intAtom 0, strAtom "", intAtom ~1], fn t =>
                  out (Ty.exn, M.MkExn (preludeGlobal "grtIOError", t)))
                | _ => raise Fail "exn_io")
          | "exn_io_full" =>
              atomSlots (env, atoms, ps, fn [code, text, file, h] =>
                letv (ioPayload, M.Tuple [text, code, file, h], fn t =>
                  out (Ty.exn, M.MkExn (preludeGlobal "grtIOError", t)))
                | _ => raise Fail "exn_io_full")
          | "exn_io_code" => call "grtIoCode"
          | "exn_io_file" => call "grtIoFile"
          | "exn_io_handle" => call "grtIoHandle"
          | "str_eq" => mid ("string_eq", arrow (s2, bool))
          | "double_pow" => mid ("real_pow", arrow (r2, realTy))
          | "arr_new" => midAs ("array_new", arrow (Ty.tuple [int, S ()], arrayOf (S ())), arrayOf (S ()))
          | "arr_set" => midAs ("array_update", arrow (Ty.tuple [arrayOf (S ()), int, S ()], unit), unit)
          | "arr_read" => midAs ("array_sub", arrow (Ty.tuple [arrayOf (S ()), int], S ()), S ())
          | "arr_size" => mid ("array_length", arrow (arrayOf (S ()), int))
          | "arr_get" =>
              (* the cell's suspension, forced: a primitive gives a value *)
              atomSlots (env, atoms, ps, fn xs =>
                letv (S (), M.Prim ("array_sub", arrow (Ty.tuple [arrayOf (S ()), int], S ()), args xs), fn sv =>
                  letv (valTy env res, forceSusp (valTy env res, sv), fn v => deliver (env, c, v, res))))
          | "exn_pattern" =>
              atomSlots (env, atoms, ps, fn [s] => out (Ty.exn, M.MkExn (preludeGlobal "grtPatternMatchFail", s))
                                          | _ => raise Fail "exn_pattern")
          | "exn_kind" => call "grtExnKind"
          | "exn_name" => call "grtExnName"
          | "exn_message" => call "grtExnMessage"
          | "catch" =>
              (case (tys, atoms) of
                 ([a], [act, h, _]) =>
                   let
                     val R = slotTy env a
                     val actTy = arrow (unit, R)
                     val handlerTy = arrow (Ty.exn, actTy)
                   in
                     atomSlot (env, act, List.nth (ps, 0), fn sAct =>
                       atomSlot (env, h, List.nth (ps, 1), fn sH =>
                         branching (env, c, fn c =>
                           let
                             val x = freshVar ()
                             val body = letv (actTy, forceSusp (actTy, sAct), fn f =>
                                          letv (R, M.App (f, [M.Unit]), fn r => deliver (env, c, r, res)))
                           in
                             M.Handle (body, x,
                                       letv (handlerTy, forceSusp (handlerTy, sH), fn g =>
                                         letv (actTy, M.App (g, [var x]), fn f =>
                                           letv (R, M.App (f, [M.Unit]), fn r => deliver (env, c, r, res)))))
                           end)))
                   end
               | _ => raise Fail "catch")
          | _ =>
              if String.isPrefix "integer_" p then
                let val op' = suffix "integer_"
                in
                  if member (op', ["lt", "le", "gt", "ge"]) then mid ("intinf_" ^ op', arrow (n2, bool))
                  else mid ("intinf_" ^ op', arrow (n2, intinfTy))
                end
              else if String.isPrefix "word_" p orelse String.isPrefix "word64_" p then
                (* Word and Word64 (the haskell2010 roadmap's D22): Mid's
                   primitives of the same names, equality poly_eq's *)
                let
                  val w64 = String.isPrefix "word64_" p
                  val T = if w64 then Ty.word64 else wordTy
                  val T2 = Ty.tuple [T, T]
                  val op' = suffix (if w64 then "word64_" else "word_")
                in
                  case op' of
                    "eq" => mid ("poly_eq", arrow (T2, bool))
                  | "ne" => notOf ("poly_eq", arrow (T2, bool))
                  | "from_int" => mid (p, arrow (int, T))
                  | "to_int" => mid (p, arrow (T, int))
                  | "to_int_x" => mid (p, arrow (T, int))
                  | _ =>
                      if member (op', ["neg", "notb"]) then mid (p, arrow (T, T))
                      else if member (op', ["lt", "le", "gt", "ge"]) then mid (p, arrow (T2, bool))
                      else if w64 andalso member (op', ["lsl", "lsr", "asr"]) then mid (p, arrow (Ty.tuple [Ty.word64, wordTy], Ty.word64))
                      else mid (p, arrow (T2, T))
                end
              else if String.isPrefix "int64_" p then
                (* Int64, a Word64's bits read signed (D22): Mid's int64
                   primitive of word64_to_int64's, a quotient's back *)
                atomSlots (env, atoms, ps, fn xs =>
                  case xs of
                    [a, b] =>
                      letv (Ty.int64, M.Prim ("word64_to_int64", arrow (Ty.word64, Ty.int64), [a]), fn a' =>
                        letv (Ty.int64, M.Prim ("word64_to_int64", arrow (Ty.word64, Ty.int64), [b]), fn b' =>
                          let val I2 = Ty.tuple [Ty.int64, Ty.int64]
                          in
                            if member (suffix "int64_", ["lt", "le", "gt", "ge"])
                            then out (valTy env res, M.Prim (p, arrow (I2, bool), [a', b']))
                            else letv (Ty.int64, M.Prim (p, arrow (I2, Ty.int64), [a', b']), fn r =>
                                   out (Ty.word64, M.Prim ("word64_from_int64", arrow (Ty.int64, Ty.word64), [r])))
                          end))
                  | _ => raise Fail "CoreToMid: int64's atoms")
              else if String.isPrefix "int_" p orelse String.isPrefix "char_" p then
                let val op' = if String.isPrefix "int_" p then suffix "int_" else suffix "char_"
                in
                  if member (op', ["lt", "le", "gt", "ge"]) then mid ("int_" ^ op', arrow (i2, bool))
                  else mid ("int_" ^ op', arrow (i2, int))
                end
              else if String.isPrefix "double_" p orelse String.isPrefix "float_" p then
                let
                  val float = String.isPrefix "float_" p
                  val op' = if float then suffix "float_" else suffix "double_"
                  (* the result of Mid's primitive, rounded where the type is Float *)
                  fun real (name, ty) = if float then rounded (name, ty) else mid (name, ty)
                  val elementary = ["sqrt", "exp", "sin", "cos", "tan", "atan", "sinh", "cosh", "tanh"]
                in
                  if member (op', ["lt", "le", "gt", "ge"]) then mid ("real_" ^ op', arrow (r2, bool))
                  else if op' = "eq" then mid ("real_eq", arrow (r2, bool))
                  else if op' = "ne" then notOf ("real_eq", arrow (r2, bool))
                  else if member (op', elementary) then real ("real_" ^ op', arrow (realTy, realTy))
                  else
                    case op' of
                      "log" => real ("real_ln", arrow (realTy, realTy))
                    | "truncate" => mid ("real_trunc", arrow (realTy, int))
                    | "floor" => mid ("real_floor", arrow (realTy, int))
                    | "ceiling" => mid ("real_ceil", arrow (realTy, int))
                    | "round" =>
                        atomSlots (env, atoms, ps, fn xs =>
                          letv (realTy, M.Prim ("real_round_r", arrow (realTy, realTy), args xs), fn r =>
                            out (int, M.Prim ("real_trunc", arrow (realTy, int), [r]))))
                    | "is_nan" => mid ("real_is_nan", arrow (realTy, bool))
                    | "is_infinite" => call "grtIsInfinite"
                    | "is_negative_zero" => call "grtIsNegativeZero"
                    | "is_denormalized" =>
                        atomSlots (env, atoms, ps, fn xs =>
                          out (bool, M.App (preludeGlobal "grtIsDenormal",
                                            args xs @ [number (if float then "1.1754943508222875E~38" else "2.2250738585072014E~308")])))
                    | "decode" => atomSlots (env, atoms, ps, fn xs =>
                                    out (i2, M.App (preludeGlobal "grtDecode", args xs @ [intAtom (if float then 24 else 53)])))
                    | "encode" =>
                        atomSlots (env, atoms, ps, fn xs =>
                          case xs of
                            [m, e] =>
                              letv (realTy, M.Prim ("int_to_real", arrow (int, realTy), [m]), fn r =>
                                if float then
                                  letv (realTy, M.Prim ("real_ldexp", arrow (Ty.tuple [realTy, int], realTy), [r, e]), fn x =>
                                    out (realTy, M.Prim ("real_to_single", arrow (realTy, realTy), [x])))
                                else out (realTy, M.Prim ("real_ldexp", arrow (Ty.tuple [realTy, int], realTy), [r, e])))
                          | _ => raise Fail "encode")
                    | _ => real ("real_" ^ op', arrow (r2, realTy))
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
      fun globalOf x = (ignore (tick ()); global x)
      val globals = List.map (fn (x, t, e) => (x, t, e, globalOf x)) vals
      (* each import of another unit, a global of the program, as its unit
         made it *)
      fun abiOf x =
        case List.find (fn (n, _) => n = x) (getOpt (imports, [])) of
          SOME (_, a) => a
        | NONE => raise Unsupported ("an import whose making no interface gives: " ^ x)
      val importGlobals =
        List.mapPartial (fn Import (x, t) => SOME (x, t, globalOf x, abiOf x) | _ => NONE) prog
      val genv =
        List.foldl (fn ((x, t, e, g), env) =>
                      bindVal (env, x, {rep = if isFunction e then Value (M.Global (g, []))
                                              else case e of Atom (Lit l) => Value (constAtom l) | _ => Lazy (M.Global (g, [])),
                                        ty = t, arity = leadingForalls t}))
                   empty globals
      val genv =
        List.foldl (fn ((x, t, g, a), env) =>
                      bindVal (env, x, {rep = case a of Suspension => Lazy (M.Global (g, [])) | _ => Value (M.Global (g, [])),
                                        ty = t, arity = leadingForalls t}))
                   genv importGlobals
      val () = globalMid := List.foldl (fn (g, m) => IntMap.insert (m, g, ()))
                              IntMap.empty (List.map #4 globals @ List.map #3 importGlobals)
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
                walk (List.foldl (fn (TyBinder (a, _), env) => bindTyvar (env, a, Ty.any)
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
                          val envT = List.foldl (fn (a, env) => bindTyvar (env, a, Ty.any)) env' ts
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
                        SOME {name, stamp, params, shape = BoxT b} =>
                          if List.exists (fn (m, _) => m = n) newtypes then
                            raise Unsupported ("a whole dictionary cast through the newtype " ^ n ^ " of another unit, which " ^
                                               "that unit makes a box, not transparent (D37)")
                          else tycons := StringMap.insert (!tycons, n, {name = name, stamp = stamp, params = params, shape = ClearT b})
                      | _ => ())
            unfolded
        end
      (* an import declared at its scheme, the exporter's: its type under
         its leading foralls, a suspension's in its susp; the expression a
         placeholder the client drops *)
      fun importDef (_, t, g, a) =
        let
          fun peel (t, env, tvs) =
            case stripEval t of
              TForall (b, _, w) => let val m = freshTyvar () in peel (w, bindTyvar (env, b, Ty.gen m), m :: tvs) end
            | t' => (env, t', List.rev tvs)
          val (env, body, tvs) = peel (t, genv, [])
          val V = valTy env body
        in M.Val (g, (tvs, case a of Suspension => suspOf V | _ => V), M.Return (M.Atom M.Unit)) end

      (* the datatypes, each with its type variables, registered in the
         order the program declares them *)
      fun declareData (t, ps, cs) =
        let
          val tvs = List.map (fn _ => freshTyvar ()) ps
          val env = ListPair.foldl (fn ((a, _), m, env) => bindTyvar (env, a, Ty.gen m)) empty (ps, tvs)
          val {stamp, ...} = valOf (tyconInfo t)
          fun conOf (i, (c, fields)) =
            let val env = List.foldl (fn ((a, _), env) => bindTyvar (env, a, Ty.any)) env (existentials (ps, fields))   (* M25 *)
            in
              (i, c, case fields of
                       [] => NONE
                     | [f] => SOME (slotTy env f)
                     | _ => SOME (Ty.tuple (List.map (slotTy env) fields)))
            end
        in Ty.bindDatatypeDirect (stamp, {params = tvs, cons = ListPair.map conOf (List.tabulate (length cs, fn i => i), cs)}) end
      val () =
        List.app (fn Data (t, ps, cs) => declareData (t, ps, cs)
                   | Newtype (t, ps, c, field) =>
                       if boxedNewtype t then
                         let
                           val tvs = List.map (fn _ => freshTyvar ()) ps
                           val env = ListPair.foldl (fn ((a, _), m, env) => bindTyvar (env, a, Ty.gen m)) empty (ps, tvs)
                           val {stamp, ...} = valOf (tyconInfo t)
                         in Ty.bindDatatypeDirect (stamp, {params = tvs, cons = [(0, c, SOME (valTy env field))]}) end
                       else ()
                   | _ => ())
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
      fun cafDef (x, t, e, g) =
        if isFunction e then NONE
        else
          case e of
            Atom (Lit l) => SOME (M.Val (g, ([], valTy genv t), M.Return (M.Atom (constAtom l))))
          | _ =>
              let
                val () = current := (e, NONE)
                fun peel (Lam (bs, body), TForall _) =
                      let
                        fun go (TyBinder (a, _) :: rest, env, want, tvs) =
                              (case want of
                                 TForall (b, _, w) =>
                                   let val m = freshTyvar ()
                                   in go (rest, bindTyvar (env, a, Ty.gen m), substTy ([(b, TVar a)], w), m :: tvs) end
                               | _ => raise Fail "CoreToMid: no forall")
                          | go ([], env, want, tvs) = (env, want, List.rev tvs, body)
                          | go _ = unlowered ("the polymorphic CAF " ^ x)
                      in go (bs, genv, t, []) end
                  | peel (e, t as TForall _) =
                      (case atForalls (t, e) of
                         SOME lam => peel (lam, t)
                       | NONE => unlowered ("the polymorphic " ^ x ^ ", bound to what is no type lambda"))
                  | peel (e, t) = (genv, t, [], e)
                val (env, t', tvs, rhs) = peel (e, t)
                val V = valTy env t'
                val scheme = (tvs, suspOf V)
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
                      val (def, code) = thunkCode (bindVal (env, p, {rep = Lazy (var tv), ty = pty, arity = 0}), x, t', rhs, [])
                      val s = freshVar ()
                      val u = freshVar ()
                      val mark = M.Prim ("thunk_selector", Ty.arrow (Ty.tuple [suspOf V, suspOf P, Ty.int], Ty.unit),
                                         [var s, var tv, intAtom i])
                    in
                      SOME (M.Val (g, scheme,
                                   M.Let (tv, ([], suspOf P), M.Prim ("unsafe_cast", Ty.arrow (suspOf P, suspOf P), [gp]),
                                          M.Fun ([def],
                                                 M.Let (s, ([], suspOf V), makeSusp (V, var code),
                                                        M.Let (u, ([], Ty.unit), mark, M.Return (M.Atom (var s))))))))
                    end
                | _ =>
                    let val (def, code) = thunkCode (env, x, t', rhs, [])
                    in SOME (M.Val (g, scheme, M.Fun ([def], M.Return (makeSusp (V, var code))))) end
              end

      val cafs = List.mapPartial (fn v as (x, _, _, _) => cafDef v handle Unsupported m => raise Unsupported ("in val " ^ x ^ ": " ^ m))
                                 globals

      (* main, run under a handler that says what no handler took and ends
         with status 1, as Core's interpreter does *)
      val main =
        case List.find (fn (x, _, _, _) => x = "main") globals of
          NONE => []
        | SOME (_, t, _, _) =>
            let
              val R = case stripEval t of TFun (_, r) => valTy genv r | _ => raise Fail "CoreToMid: main is no function"
              val x = freshVar ()
              val run =
                atomValue (genv, Var "main", fn (m, _) => letv (R, M.App (m, [M.Unit]), fn _ => M.Return (M.Atom M.Unit)))
              fun concat (a, b) = M.Prim ("string_concat", Ty.arrow (s2, Ty.string), [a, b])
              val handler =
                letv (Ty.string, M.App (preludeGlobal "grtExnName", [var x]), fn n =>
                  letv (Ty.string, M.App (preludeGlobal "grtEndText", [var x]), fn msg =>
                    letv (Ty.string, concat (strAtom "rhc: bottom: ", n), fn a =>
                      letv (Ty.string, concat (a, strAtom ": "), fn b =>
                        letv (Ty.string, concat (b, msg), fn d =>
                          letv (Ty.string, concat (d, strAtom "\n"), fn e =>
                            letv (Ty.unit, M.Prim ("print_err", Ty.arrow (Ty.string, Ty.unit), [e]), fn _ =>
                              letv (Ty.unit, M.Prim ("exit", Ty.arrow (Ty.int, Ty.unit), [intAtom 1]), fn _ =>
                                M.Return (M.Atom M.Unit)))))))))
            in [M.Do ([], M.Handle (run, x, handler))] end

      (* the import placeholders, made last *)
      val importDefs = List.map importDef importGlobals

      (* the prelude and the families the program names, Mid's text, read
         as Mid; each global the program names of them the one it took *)
      val preludeDefs =
        let
          val text = String.concat (prelude :: List.mapPartial (fn {name, midText, ...} : CorePrimFamily.family =>
                                                                  if member (name, !familiesUsed) then SOME midText else NONE)
                                                                CorePrim.families)
          fun named n =
            case StringMap.find (!preludeStamps, n) of
              SOME s => SOME s
            | NONE => if member (n, shared) then (case preludeGlobal n of M.Global (s, _) => SOME s | _ => NONE) else NONE
        in
          MidText.parseWith {stamp = Stamp.fresh, tycon = freshTycon, named = named} text
          handle MidText.Syntax msg => raise Error.Bug ("Mid's reader refuses the prelude of Core to Mid: " ^ msg)
        end
    in
      {program = preludeDefs @ List.map integerDef (List.rev (!integerLits)) @ importDefs
                 @ (if null functions then [] else [M.Funs functions]) @ cafs @ main,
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

  fun program ({fault}, prog) =
    #program (compile ({fault = fault, imports = NONE, makesShared = true, newtypes = [], global = fn _ => Stamp.fresh ()}, prog))
  fun unit ({fault, imports, makesShared, newtypes, global}, prog) =
    compile ({fault = fault, imports = SOME imports, makesShared = makesShared, newtypes = newtypes, global = global}, prog)
end
