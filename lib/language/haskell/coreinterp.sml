(* Sestoft's machine for Core (coreinterp_sig.sml): a control, which is an
   expression to evaluate in an environment, a cell to force, a value to
   return or an exception to raise, and a stack of frames, each step a
   transition from one state to the next in one loop. A cell is a value, a
   suspension, or a suspension under evaluation, a hole, which keeps its
   expression so that a raise can put it back. *)
structure CoreInterp : CORE_INTERP =
struct
  open Core

  structure F = CorePrimFamily

  datatype outcome = Exit of int | Raised of string * string | TooDeep | OutOfSteps

  exception Stuck of string

  datatype value =
      VCon of int * cell vector
    | VFun of (string * bool) list * exp * cell StringMap.map     (* value parameters, each strict or not *)
    | VInt of int
    | VInteger of IntInf.int
    | VChar of int
    | VDouble of real
    | VStr of string
    | VWorld
    | VUTuple of cell vector
    | VExn of int * string * (int * string * int)   (* its kind, its message, an IOError's code, file and handle *)
    | VArr of cell array
    | VRef of cell ref
  and state = Value of value | Thunk of exp * cell StringMap.map | Hole of exp * cell StringMap.map
  withtype cell = state ref

  type env = cell StringMap.map

  datatype frame =
      Apply of cell list              (* arguments waiting for a function *)
    | Update of cell * exp * env      (* a cell under evaluation, and what it was *)
    | Alts of string * alt list * env (* a case waiting for its scrutinee *)
    | Catch of cell * cell            (* a handler, and the state token it is given *)
    | Stop                            (* the bottom of a callback's stack: what its function gives, or raises, ends it *)

  datatype control =
      Eval of exp * env
    | Force of cell
    | Return of value
    | Throw of value
    | Halt of int
    | Finish of outcome               (* the end of the program, which a callback reached *)

  fun stuck msg = raise Stuck msg

  (* A callback of a foreign call (CorePrimFfi) runs its function in a
     machine of its own, Stop at the bottom of its stack, which ends it:
     with its value or its exception and the steps taken so far. Its
     exception passes through C to the call, which raises it (`Thrown`,
     CorePrimFfi's invoke); the program's end in it passes too (`Ended`). *)
  exception Stopped of value * int
  exception StoppedRaise of value * int
  exception Thrown of value
  exception Ended of {outcome : outcome, steps : int}

  (* ---- Exceptions ---- *)

  fun kindNumber name =
    let fun go (_, []) = stuck ("no kind of exception " ^ name)
          | go (i, k :: rest) = if k = name then i else go (i + 1, rest)
    in go (0, CorePrim.exnKinds) end
  fun exn (name, msg) = VExn (kindNumber name, msg, (0, "", ~1))
  val nonTermination = exn ("NonTermination", "<<loop>>")

  (* ---- Primitives ---- *)

  val bool = fn b => VCon (if b then 1 else 0, Vector.fromList [])
  fun value (c : cell) =
    case !c of
      Value v => v
    | _ => stuck "a primitive is given a suspension where it wants a value"
  fun int c = case value c of VInt i => i | _ => stuck "a primitive is given what is not an Int"
  fun integer c = case value c of VInteger i => i | _ => stuck "a primitive is given what is not an Integer"
  fun char c = case value c of VChar i => i | _ => stuck "a primitive is given what is not a Char"
  fun double c = case value c of VDouble r => r | _ => stuck "a primitive is given what is not a Double"
  fun str c = case value c of VStr s => s | _ => stuck "a primitive is given what is not a Str"
  fun exnOf c = case value c of v as VExn _ => v | _ => stuck "a primitive is given what is not an Exn"
  fun refOf c = case value c of VRef r => r | _ => stuck "a primitive is given what is not a Ref"
  fun arrOf c = case value c of VArr a => a | _ => stuck "a primitive is given what is not an Arr"
  fun cell v : cell = ref (Value v)
  val world = VWorld

  (* the bytes of code point c in UTF-8 (including surrogates, which Haskell Char spans) *)
  fun utf8 c =
    if c >= 0xD800 andalso c <= 0xDFFF then
      let
        fun byte b = String.str (Char.chr b)
        fun cont (v, below) = byte (128 + (v div below) mod 64)
      in byte (224 + c div 4096) ^ cont (c, 64) ^ cont (c, 1) end
    else Utf8.encode c

  (* the text of a real as Mid's real_to_string gives it (format_real of
     runtime/prims.c): twelve significant digits, ~ for a minus, E for the
     exponent, and .0 where there is neither point nor exponent *)
  fun realText d =
    if Real.isNan d then "nan"
    else
      let val s = Real.fmt (StringCvt.GEN (SOME 12)) d
      in if CharVector.exists (fn c => c = #"." orelse c = #"E" orelse c = #"i") s then s else s ^ ".0" end

  (* a Double rounded to binary32, as Mid's real_to_single does: a Float
     is a Double that binary32 represents (D23) *)
  fun single r = Real32.toLarge (Real32.fromLarge IEEEReal.TO_NEAREST r)

  (* the elementary functions of Mid's real primitives: Math's, which are
     those primitives in Rune's Basis *)
  val elementary =
    [("sqrt", Math.sqrt), ("exp", Math.exp), ("log", Math.ln), ("sin", Math.sin), ("cos", Math.cos), ("tan", Math.tan),
     ("atan", Math.atan), ("sinh", Math.sinh), ("cosh", Math.cosh), ("tanh", Math.tanh)]

  (* a conversion to Int, as Mid's real_trunc and the others are: Domain for
     a NaN, Overflow past Int's range *)
  fun toInt (f : real -> int) r = if Real.isNan r then raise Domain else f r

  (* m and e of m * 2^e, m an integer of `bits` bits, or 0 and 0 for a zero:
     as real_frexp_man and real_frexp_exp give them, man in [0.5, 1) *)
  fun decode bits r =
    if Real.== (r, 0.0) then (0, 0)
    else
      let val {man, exp} = Real.toManExp r
      in (toInt Real.trunc (Real.fromManExp {man = man, exp = bits}), exp - bits) end

  (* C's pow, as Mid's real_pow: 1 for a base of 1 whatever the exponent,
     and for a base of -1 and an infinite exponent, where the Basis's
     Math.pow gives NaN *)
  fun pow (x, y) =
    if Real.== (x, 1.0) then 1.0
    else if Real.== (Real.abs x, 1.0) andalso not (Real.isNan y) andalso not (Real.isFinite y) then 1.0
    else Math.pow (x, y)

  (* the arithmetic of a type, by the name after its prefix *)
  fun arith (name, get, make, ops) args =
    case args of
      [a, b] =>
        (case List.find (fn (n, _) => n = name) ops of
           SOME (_, f) => Return (make (f (get a, get b)))
         | NONE => stuck ("no primitive " ^ name))
    | _ => stuck ("a primitive of two arguments is given " ^ Int.toString (length args))

  fun compare (get, lt, eq) (rel, args) =
    case args of
      [a, b] =>
        let val (x, y) = (get a, get b)
        in Return (bool (case rel of
                           "eq" => eq (x, y) | "ne" => not (eq (x, y)) | "lt" => lt (x, y)
                         | "le" => not (lt (y, x)) | "gt" => lt (y, x) | "ge" => not (lt (x, y))
                         | _ => stuck ("no comparison " ^ rel)))
        end
    | _ => stuck "a comparison of two arguments is given others"

  (* a primitive of a family (CorePrimFamily): its arguments, the state
     token left out, given to its run, and its result given as its type
     says, with the token where it is an action. A function argument runs,
     given its arguments, in a machine of its own (`enter`), and what it
     raises is raised by the primitive *)
  fun family (p, run, args, enter : value * cell list -> value) =
    let
      val ty = case CorePrim.find p of SOME {ty, ...} => ty | NONE => stuck ("no primitive " ^ p)
      fun params (TFun (q, r)) = let val (qs, res) = params r in (q :: qs, res) end
        | params t = ([], t)
      fun isWorld t = case stripEval t of TCon "World" => true | _ => false
      val (ps, res) = params ty
      fun back v =
        case v of
          F.Int i => VInt i | F.Str s => VStr s | F.Bool b => bool b | F.Unit => world | F.Real r => VDouble r
        | F.Word w => VInteger (Word64.toLargeInt w)
        | F.Fun _ => stuck (p ^ " gives a function")
      fun given v =
        case v of
          VInt i => F.Int i
        | VStr s => F.Str s
        | VCon (t, _) => F.Bool (t = 1)
        | VDouble r => F.Real r
        | VWorld => F.Unit
        | VInteger i => F.Word (Word64.fromLargeInt i)   (* a Word64's, in [0, 2^64) *)
        | _ => stuck (p ^ " is given what is no Int, Str, Bool, Double or Word64")
      fun function (f, q) =
        let
          val (qs, r) = params (stripEval q)
          fun cells ([], []) = []
            | cells (q :: qs, vs) =
                if isWorld q then cell world :: cells (qs, vs)
                else (case vs of v :: rest => cell (back v) :: cells (qs, rest) | [] => stuck (p ^ "'s function is given too few"))
            | cells ([], _ :: _) = stuck (p ^ "'s function is given too many")
          fun result v =
            case (stripEval r, v) of
              (TUTuple ts, VUTuple cs) =>
                (case List.filter (fn (t, _) => not (isWorld t)) (ListPair.zip (ts, Vector.foldr op :: [] cs)) of
                   [] => F.Unit
                 | [(_, c)] => given (value c)
                 | _ => stuck (p ^ "'s function gives more than one"))
            | _ => given v
        in
          F.Fun (fn vs => result (enter (f, cells (qs, vs))))
        end
      fun arg (c, q) =
        if isWorld q then NONE
        else SOME (case (stripEval q, value c) of
                     (TFun _, f as VFun _) => function (f, q)
                   | (_, v) => given v)
      val given = List.mapPartial arg (ListPair.zip (args, ps))
    in
      (case stripEval res of
         TCon "World" => (ignore (run given); Return world)
       | TUTuple [_, _] => Return (VUTuple (Vector.fromList [cell world, cell (back (run given))]))
       | _ => Return (back (run given)))
      handle F.IOError (code, text, file, h) => Throw (VExn (kindNumber "IOError", text, (code, file, h)))
           | Thrown e => Throw e
    end

  (* p's result on its argument cells, and the frames it pushes *)
  fun prim (p, args, out, err, enter) : control * frame list =
    let
      fun only c = (c, [])
      fun under (prefix, rest) = String.isPrefix prefix p andalso (rest := String.extract (p, size prefix, NONE); true)
      val rest = ref ""
      val intOps = [("add", Int.+), ("sub", Int.-), ("mul", Int.* ), ("quot", Int.quot), ("rem", Int.rem),
                    ("div", Int.div), ("mod", Int.mod)]
      val integerOps = [("add", IntInf.+), ("sub", IntInf.-), ("mul", IntInf.* ), ("quot", IntInf.quot),
                        ("rem", IntInf.rem), ("div", IntInf.div), ("mod", IntInf.mod)]
      val doubleOps = [("add", Real.+), ("sub", Real.-), ("mul", Real.* ), ("div", Real./), ("atan2", Math.atan2)]
      val floatOps = List.map (fn (n, f) => (n, single o f)) doubleOps
      val cmp = ["eq", "ne", "lt", "le", "gt", "ge"]
      fun one args = case args of [a] => a | _ => stuck (p ^ " takes one argument")
      (* Word and Word64 (the haskell2010 roadmap's D22): an Integer of the
         bits, from 0, as Mid's word and Word64.word do them; int64's the 64
         bits read signed, as Mid's int64 primitives of word64_to_int64's *)
      fun words (rel, args) =
        let
          val big = IntInf.fromInt
          val bits = if String.isPrefix "word_" p then getOpt (Int.precision, 63) else 64
          val m = IntInf.pow (big 2, bits)
          fun norm i = VInteger (IntInf.mod (i, m))
          fun signed i = if IntInf.>= (i, IntInf.div (m, big 2)) then IntInf.- (i, m) else i
          fun w c = case value c of VInteger i => i | _ => stuck "a primitive is given what is not a Word"
          fun toInt i = VInt (Int.fromLarge i)
          fun count c = let val n = w c in if IntInf.>= (n, big bits) then NONE else SOME (Word.fromLargeInt n) end
          val s = String.isPrefix "int64_" p
          fun get c = if s then signed (w c) else w c
        in
          case (rel, args) of
            ("from_int", [a]) => Return (norm (Int.toLarge (int a)))
          | ("to_int_x", [a]) => Return (toInt (signed (w a)))
          | ("to_int", [a]) => Return (toInt (w a))
          | ("neg", [a]) => Return (norm (IntInf.~ (w a)))
          | ("notb", [a]) => Return (norm (IntInf.- (IntInf.- (m, big 1), w a)))
          | ("lsl", [a, n]) => Return (case count n of SOME k => norm (IntInf.<< (w a, k)) | NONE => norm (big 0))
          | ("lsr", [a, n]) => Return (case count n of SOME k => norm (IntInf.~>> (w a, k)) | NONE => norm (big 0))
          | ("asr", [a, n]) => Return (norm (IntInf.~>> (signed (w a), case count n of SOME k => k | NONE => Word.fromInt (bits - 1))))
          | _ =>
              if List.exists (fn c => c = rel) cmp then compare (get, IntInf.<, op =) (rel, args)
              else
                case args of
                  [a, b] =>
                    let
                      val (x, y) = (get a, get b)
                      val r = case rel of
                                "add" => IntInf.+ (x, y)
                              | "sub" => IntInf.- (x, y)
                              | "mul" => IntInf.* (x, y)
                              | "div" => if s then IntInf.div (x, y) else IntInf.quot (x, y)
                              | "mod" => if s then IntInf.mod (x, y) else IntInf.rem (x, y)
                              | "quot" => IntInf.quot (x, y)
                              | "rem" => IntInf.rem (x, y)
                              | "andb" => IntInf.andb (x, y)
                              | "orb" => IntInf.orb (x, y)
                              | "xorb" => IntInf.xorb (x, y)
                              | _ => stuck ("no primitive " ^ p)
                    in
                      (* int64's quotient of the least by -1 is past the range *)
                      if s andalso IntInf.>= (r, IntInf.div (m, big 2)) then raise Overflow else Return (norm r)
                    end
                | _ => stuck (p ^ " takes two arguments")
        end
      fun result () =
        case (p, args) of
          ("int_neg", _) => Return (VInt (Int.~ (int (one args))))
        | ("integer_neg", _) => Return (VInteger (IntInf.~ (integer (one args))))
        | ("double_neg", _) => Return (VDouble (Real.~ (double (one args))))
        | ("integer_from_int", _) => Return (VInteger (Int.toLarge (int (one args))))
        | ("integer_to_int", _) => Return (VInt (Int.fromLarge (integer (one args))))
        | ("integer_to_int_wrap", _) => Return (VInt (CorePrim.wrap (integer (one args))))
        | ("char_ord", _) => Return (VInt (char (one args)))
        | ("char_chr", _) =>
            let val c = int (one args) in if c < 0 orelse c > 1114111 then Throw (exn ("Chr", "chr")) else Return (VChar c) end
        | ("double_from_int", _) => Return (VDouble (Real.fromInt (int (one args))))
        | ("double_to_str", _) => Return (VStr (realText (double (one args))))
        | ("str_size", _) => Return (VInt (size (str (one args))))
        | ("str_byte", [s, i]) => Return (VInt (Char.ord (String.sub (str s, int i))))
        | ("str_concat", [a, b]) => Return (VStr (str a ^ str b))
        | ("str_from_char", _) => Return (VStr (utf8 (char (one args))))
        | ("print_str", [s, _]) => (out (str s); Return world)
        | ("print_err", [s, _]) => (err (str s); Return world)
        | ("exit", [n, _]) => Halt (int n)
        | ("ref_new", [x, _]) => Return (VUTuple (Vector.fromList [cell world, cell (VRef (ref x))]))
        | ("ref_get", [r, _]) => Return (VUTuple (Vector.fromList [cell world, !(refOf r)]))
        | ("ref_set", [r, x, _]) => (refOf r := x; Return world)
        | ("real_world", []) => Return world
        | ("sel_mark", _) => Return world   (* the collector's rule, D17's C: nothing to the interpreter *)
        | ("raise", _) => Throw (exnOf (one args))
        | ("raise_io", [e, _]) => Throw (exnOf e)
        | ("exn_error", _) => Return (exn ("ErrorCall", str (one args)))
        | ("exn_io", _) => Return (exn ("IOError", str (one args)))
        | ("exn_io_full", [code, text, file, h]) => Return (VExn (kindNumber "IOError", str text, (int code, str file, int h)))
        | ("exn_io_code", _) => (case exnOf (one args) of VExn (1, _, (c, _, _)) => Return (VInt c) | _ => Return (VInt 0))
        | ("exn_io_file", _) => (case exnOf (one args) of VExn (1, _, (_, f, _)) => Return (VStr f) | _ => Return (VStr ""))
        | ("exn_io_handle", _) => (case exnOf (one args) of VExn (1, _, (_, _, h)) => Return (VInt h) | _ => Return (VInt ~1))
        | ("str_eq", [a, b]) => Return (bool (str a = str b))
        | ("double_pow", [a, b]) => Return (VDouble (pow (double a, double b)))
        | ("arr_new", [n, x, _]) => Return (VUTuple (Vector.fromList [cell world, cell (VArr (Array.array (int n, x)))]))
        | ("arr_set", [a, i, x, _]) => (Array.update (arrOf a, int i, x); Return world)
        | ("arr_read", [a, i, _]) => Return (VUTuple (Vector.fromList [cell world, Array.sub (arrOf a, int i)]))
        | ("arr_size", [a]) => Return (VInt (Array.length (arrOf a)))
        | ("con_tag", [x]) => (case value x of VCon (t, _) => Return (VInt t) | _ => stuck "con_tag of what is no constructor's")
        | ("stable_cast", [x]) => Return (value x)

        | ("exn_pattern", _) => Return (exn ("PatternMatchFail", str (one args)))
        | ("exn_kind", _) => (case exnOf (one args) of VExn (k, _, _) => Return (VInt k) | _ => stuck "exn_kind")
        | ("exn_name", _) => (case exnOf (one args) of VExn (k, _, _) => Return (VStr (List.nth (CorePrim.exnKinds, k)))
                                                     | _ => stuck "exn_name")
        | ("exn_message", _) => (case exnOf (one args) of VExn (_, m, _) => Return (VStr m) | _ => stuck "exn_message")
        | ("str_extract", [s, i, n]) => Return (VStr (String.substring (str s, int i, int n)))
        | ("float_neg", _) => Return (VDouble (Real.~ (double (one args))))
        | ("float_from_int", _) => Return (VDouble (single (Real.fromInt (int (one args)))))
        | ("float_from_double", _) => Return (VDouble (single (double (one args))))
        | ("float_to_double", _) => Return (VDouble (double (one args)))
        | ("float_to_str", _) => Return (VStr (realText (double (one args))))
        | ("h_open", [path, mode, _]) =>
            Return (VUTuple (Vector.fromList [cell world, cell (VInt (CoreFiles.openFile (str path, int mode)))]))
        | ("h_close", [h, _]) => (CoreFiles.close (int h); Return world)
        | ("h_read", [h, n, _]) =>
            (Return (VUTuple (Vector.fromList [cell world, cell (VStr (CoreFiles.read (int h, int n)))]))
             handle OS.SysErr _ => Throw (VExn (kindNumber "IOError", "read failed", (8, "", int h))))
        | ("h_write", [h, s, _]) =>
            let
              fun gave ok = Return (VUTuple (Vector.fromList [cell world, cell (bool ok)]))
            in
              case int h of
                1 => (out (str s); gave true)
              | 2 => (err (str s); gave true)
              | k => gave (CoreFiles.write (k, str s))
            end
        | ("h_flush", [h, _]) => ((if int h = 1 then TextIO.flushOut TextIO.stdOut else ()); Return world)
        | ("h_error", [_]) => Return (VUTuple (Vector.fromList [cell world, cell (VStr (!CoreFiles.lastError))]))
        | ("interleave", [action, _]) =>
            let
              val env = StringMap.insert (StringMap.insert (StringMap.empty, "action", action), "w", cell world)
              val run = Case (App (Atom (Var "action"), [ValArg (Var "w")]), "r", [AltUTuple (["_", "x"], Atom (Var "x"))])
            in
              Return (VUTuple (Vector.fromList [cell world, ref (Thunk (run, env))]))
            end
        | _ =>
            if under ("word_", rest) orelse under ("word64_", rest) orelse under ("int64_", rest) then words (!rest, args)
            else if under ("int_", rest) then
              if List.exists (fn c => c = !rest) cmp then compare (int, Int.<, op =) (!rest, args)
              else arith (!rest, int, VInt, intOps) args
            else if under ("integer_", rest) then
              if List.exists (fn c => c = !rest) cmp then compare (integer, IntInf.<, op =) (!rest, args)
              else arith (!rest, integer, VInteger, integerOps) args
            else if under ("char_", rest) then compare (char, Int.<, op =) (!rest, args)
            else if under ("double_", rest) orelse under ("float_", rest) then
              let
                val round = if String.isPrefix "float_" p then single else (fn r => r)
                val bits = if String.isPrefix "float_" p then 24 else 53
                (* the least positive normal number of the type *)
                val normal = if String.isPrefix "float_" p then Real.fromManExp {man = 1.0, exp = ~126} else Real.minNormalPos
                fun test f = Return (bool (f (double (one args))))
              in
                if List.exists (fn c => c = !rest) cmp then compare (double, Real.<, Real.==) (!rest, args)
                else
                  case (!rest, List.find (fn (n, _) => n = !rest) elementary) of
                    (_, SOME (_, f)) => Return (VDouble (round (f (double (one args)))))
                  | ("truncate", _) => Return (VInt (toInt Real.trunc (double (one args))))
                  | ("round", _) => Return (VInt (toInt (Real.trunc o Real.realRound) (double (one args))))
                  | ("ceiling", _) => Return (VInt (toInt Real.ceil (double (one args))))
                  | ("floor", _) => Return (VInt (toInt Real.floor (double (one args))))
                  | ("is_nan", _) => test Real.isNan
                  | ("is_infinite", _) => test (fn r => not (Real.isNan r) andalso Real.isNan (r - r))
                  | ("is_negative_zero", _) => test (fn r => Real.== (r, 0.0) andalso Real.signBit r)
                  | ("is_denormalized", _) => test (fn r => not (Real.== (r, 0.0)) andalso Real.< (Real.abs r, normal))
                  | ("decode", _) =>
                      let val (m, e) = decode bits (double (one args))
                      in Return (VUTuple (Vector.fromList [cell (VInt m), cell (VInt e)])) end
                  | ("encode", _) =>
                      (case args of
                         [m, e] =>
                           let
                             val mv = int m
                             val ev = int e
                           in
                             if Int.abs ev > 1500 then
                               Return (VDouble (round (Real.fromManExp {man = Real.fromInt mv, exp = ev})))
                             else
                               let
                                 val two = IntInf.fromInt 2
                                 val r =
                                   if ev >= 0 then Rational.fromIntInf (IntInf.* (IntInf.fromInt mv, IntInf.pow (two, ev)))
                                   else Rational.make (IntInf.fromInt mv, IntInf.pow (two, ~ev))
                                 val v =
                                   if String.isPrefix "float_" p then Real32.toLarge (Rational.toReal32 r)
                                   else Rational.toReal r
                               in
                                 Return (VDouble v)
                               end
                           end
                       | _ => stuck (p ^ " takes two arguments"))
                  | _ => arith (!rest, double, VDouble, if String.isPrefix "float_" p then floatOps else doubleOps) args
              end
            else
              case CorePrim.familyOf p of
                SOME (_, {run, ...}) => family (p, run, args, enter)
              | NONE => stuck ("no primitive " ^ p ^ " of " ^ Int.toString (length args) ^ " arguments")
    in
      case (p, args) of
        ("catch", [action, handler, w]) => (Force action, [Apply [w], Catch (handler, w)])
      | ("arr_get", [a, i]) => (Force (Array.sub (arrOf a, int i)), [])
      | _ =>
          (* Int modulo 2^63 and its bits (the haskell2010 roadmap's D21 and
             D22), as Mid's primitives do them *)
          case (CorePrim.intWrapping p, args) of
            (SOME f, [a]) => only (Return (VInt (f (int a, 0))))
          | (SOME f, [a, b]) => only (Return (VInt (f (int a, int b))))
          | _ => only (result ())
    end
    handle Overflow => (Throw (exn ("Overflow", "arithmetic overflow")), [])
         | Div => (Throw (exn ("Div", "divide by zero")), [])
         | Subscript => (Throw (exn ("Subscript", "index out of range")), [])
         | Size => (Throw (exn ("Subscript", "index out of range")), [])
         | Domain => (Throw (exn ("Domain", "domain")), [])

  (* what the end of a program says of an exception no handler took: an
     IOError's text as the library's Show IOError gives it, a user's
     "user error (TEXT)"; any other's message *)
  fun endText (k, m, code) = if k = kindNumber "IOError" andalso code = 0 then "user error (" ^ m ^ ")" else m

  (* ---- The machine ---- *)

  fun run {program, steps = limit, depth = most, out, err} =
    let
      (* the constructors' tags, by name *)
      val tags =
        List.foldl (fn (Data (_, _, cons), m) =>
                         #2 (List.foldl (fn ((c, _), (i, m)) => (i + 1, StringMap.insert (m, c, i))) (0, m) cons)
                     | (_, m) => m)
                   StringMap.empty (builtinData @ program)
      fun tagOf c = case StringMap.find (tags, c) of SOME t => t | NONE => stuck ("no constructor " ^ c)
      (* each data type's number of constructors, by name: tag_con's table *)
      val counts =
        List.foldl (fn (Data (t, _, cons), m) => StringMap.insert (m, t, length cons) | (_, m) => m)
                   StringMap.empty (builtinData @ program)
      fun lookup (env, x) = case StringMap.find (env, x) of SOME c => c | NONE => stuck ("the variable " ^ x ^ " is not bound")
      fun litValue l =
        case l of
          LInt i => VInt (Int.fromLarge i)
        | LInteger i => VInteger i
        | LChar c => VChar c
        | LDouble s => VDouble (valOf (Real.fromString s))
        | LFloat s => VDouble (Real32.toLarge (valOf (Real32.fromString s)))
        | LStr s => VStr s
      fun atomCell env (Var x) = lookup (env, x)
        | atomCell _ (Lit l) = cell (litValue l)
      fun params bs = List.mapPartial (fn ValBinder (x, t) => SOME (x, isEval t) | TyBinder _ => NONE) bs
      fun bind (env, x, c) = if x = "_" then env else StringMap.insert (env, x, c)
      (* what a let puts in its cell: a value where the expression is one *)
      fun alloc (e, env) : state =
        case e of
          Lam (bs, body) => (case params bs of [] => Thunk (e, env) | ps => Value (VFun (ps, body, env)))
        | Con (c, _, atoms) => Value (VCon (tagOf c, Vector.fromList (List.map (atomCell env) atoms)))
        | Atom (Lit l) => Value (litValue l)
        | _ => Thunk (e, env)

      (* the global environment: every value of the top level in scope of all *)
      val globals = List.foldl (fn (Val (x, _, _), env) => StringMap.insert (env, x, ref (Value VWorld)) | (_, env) => env)
                               StringMap.empty program
      val () = List.app (fn Val (x, _, e) => lookup (globals, x) := alloc (e, globals) | _ => ()) program
      val main = case StringMap.find (globals, "main") of SOME c => c | NONE => stuck "the program has no main"

      fun matchAlt (v, alts, env) =
        let
          fun default [] = stuck "no alternative of a case matches its value"
            | default (AltDefault rhs :: _) = Eval (rhs, env)
            | default (_ :: rest) = default rest
          fun go [] = default alts
            | go (alt :: rest) =
                case (alt, v) of
                  (AltCon (c, xs, rhs), VCon (tag, fields)) =>
                    if tagOf c = tag then
                      Eval (rhs, ListPair.foldl (fn (x, f, env) => bind (env, x, f)) env (xs, Vector.foldr op :: [] fields))
                    else go rest
                | (AltConEx (c, _, xs, rhs), VCon (tag, fields)) =>
                    if tagOf c = tag then
                      Eval (rhs, ListPair.foldl (fn (x, f, env) => bind (env, x, f)) env (xs, Vector.foldr op :: [] fields))
                    else go rest
                | (AltLit (LInt i, rhs), VInt j) => if Int.toLarge j = i then Eval (rhs, env) else go rest
                | (AltLit (LChar i, rhs), VChar j) => if i = j then Eval (rhs, env) else go rest
                | (AltLit (LInteger i, rhs), VInteger j) => if i = j then Eval (rhs, env) else go rest
                | (AltUTuple (xs, rhs), VUTuple cs) =>
                    Eval (rhs, ListPair.foldl (fn (x, f, env) => bind (env, x, f)) env (xs, Vector.foldr op :: [] cs))
                | _ => go rest
        in go alts end

      (* the function v applied to the argument cells args *)
      fun applyFun (v, args, stack, depth) =
        case v of
          VFun (ps, body, env) =>
            let
              fun go (env, (x, strict) :: ps, c :: cs) =
                    (case (strict, !c) of
                       (true, Value _) => go (bind (env, x, c), ps, cs)
                     | (true, _) => stuck ("a suspension is given to the strict parameter " ^ x)
                     | _ => go (bind (env, x, c), ps, cs))
                | go (env, [], cs) =
                    (Eval (body, env), if null cs then stack else Apply cs :: stack, if null cs then depth else depth + 1)
                | go (env, ps, []) = (Return (VFun (ps, body, env)), stack, depth)
            in go (env, ps, args) end
        | _ => stuck "a value that is not a function is applied"

      fun loop (control, stack, depth, steps) =
        if depth > most then {outcome = TooDeep, steps = steps}
        else if (case limit of SOME n => steps >= n | NONE => false) then {outcome = OutOfSteps, steps = steps}
        else
          let val steps = steps + 1
          in
            case control of
              Halt n => {outcome = Exit n, steps = steps}
            | Finish outcome => {outcome = outcome, steps = steps}
            | Eval (e, env) =>
                (case e of
                   Atom (Var x) => loop (Force (lookup (env, x)), stack, depth, steps)
                 | Atom (Lit l) => loop (Return (litValue l), stack, depth, steps)
                 | App (f, args) =>
                     (case List.mapPartial (fn ValArg a => SOME (atomCell env a) | TyArg _ => NONE) args of
                        [] => loop (Eval (f, env), stack, depth, steps)
                      | cells => loop (Eval (f, env), Apply cells :: stack, depth + 1, steps))
                 | Lam (bs, body) =>
                     (case params bs of
                        [] => loop (Eval (body, env), stack, depth, steps)
                      | ps => loop (Return (VFun (ps, body, env)), stack, depth, steps))
                 | Let (x, _, rhs, body) => loop (Eval (body, bind (env, x, ref (alloc (rhs, env)))), stack, depth, steps)
                 | LetRec (bs, body) =>
                     let
                       val cells = List.map (fn (x, _, _) => (x, ref (Value VWorld))) bs
                       val env' = List.foldl (fn ((x, c), env) => bind (env, x, c)) env cells
                       val () = ListPair.app (fn ((_, c), (_, _, rhs)) => c := alloc (rhs, env')) (cells, bs)
                     in loop (Eval (body, env'), stack, depth, steps) end
                 | Case (scrut, b, alts) => loop (Eval (scrut, env), Alts (b, alts, env) :: stack, depth + 1, steps)
                 | Con (c, _, atoms) =>
                     loop (Return (VCon (tagOf c, Vector.fromList (List.map (atomCell env) atoms))), stack, depth, steps)
                 | Prim ("tag_con", [t], [a]) =>
                     let
                       val n = int (atomCell env a)
                       val count = case spine t of (TCon c, _) => StringMap.find (counts, c) | _ => NONE
                     in
                       case count of
                         SOME k =>
                           if n >= 0 andalso n < k then loop (Return (VCon (n, Vector.fromList [])), stack, depth, steps)
                           else stuck ("tag_con of " ^ Int.toString n ^ ", no tag of " ^ CoreText.showTy t)
                       | NONE => stuck ("tag_con at " ^ CoreText.showTy t ^ ", which is no data type")
                     end
                 | Prim (p, _, atoms) =>
                     let
                       val used = ref steps
                       val (c, frames) = prim (p, List.map (atomCell env) atoms, out, err, enter (used, depth))
                                         handle Ended {outcome, steps = n} => (used := n; (Finish outcome, []))
                     in loop (c, frames @ stack, depth + length frames, !used) end
                 | UTuple atoms => loop (Return (VUTuple (Vector.fromList (List.map (atomCell env) atoms))), stack, depth, steps)
                 | Cast (e, _) => loop (Eval (e, env), stack, depth, steps))
            | Force c =>
                (case !c of
                   Value v => loop (Return v, stack, depth, steps)
                 | Thunk (e, env) => (c := Hole (e, env); loop (Eval (e, env), Update (c, e, env) :: stack, depth + 1, steps))
                 | Hole _ => loop (Throw nonTermination, stack, depth, steps))
            | Return v =>
                (case stack of
                   [] => {outcome = Exit 0, steps = steps}
                 | Update (c, _, _) :: rest => (c := Value v; loop (Return v, rest, depth - 1, steps))
                 | Apply args :: rest =>
                     let val (control, stack, depth) = applyFun (v, args, rest, depth - 1)
                     in loop (control, stack, depth, steps) end
                 | Alts (b, alts, env) :: rest => loop (matchAlt (v, alts, bind (env, b, cell v)), rest, depth - 1, steps)
                 | Catch _ :: rest => loop (Return v, rest, depth - 1, steps)
                 | Stop :: _ => raise Stopped (v, steps))
            | Throw e =>
                (case stack of
                   [] => {outcome = case e of VExn (k, m, (code, _, _)) => Raised (List.nth (CorePrim.exnKinds, k), endText (k, m, code))
                                            | _ => Raised ("?", ""),
                          steps = steps}
                 | Update (c, e', env) :: rest => (c := Thunk (e', env); loop (Throw e, rest, depth - 1, steps))
                 | Catch (handler, w) :: rest => loop (Force handler, Apply [cell e, w] :: rest, depth, steps)
                 | Stop :: _ => raise StoppedRaise (e, steps)
                 | _ :: rest => loop (Throw e, rest, depth - 1, steps))
          end

      (* a callback's function f given its argument cells, run to its value
         in a machine of its own above the call's (CorePrimFfi); its steps
         the program's *)
      and enter (used, depth) (f, args) =
        (case loop (Return f, [Apply args, Stop], depth + 2, !used) of
           ending => raise Ended ending)
        handle Stopped (v, n) => (used := n; v)
             | StoppedRaise (e, n) => (used := n; raise Thrown e)
    in
      CoreFiles.reset ();
      CorePrimFfi.reset ();
      loop (Force main, [Apply [cell world]], 1, 0)
    end
end
