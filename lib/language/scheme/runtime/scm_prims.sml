(* Unified Scheme primitive dispatcher backing `ScmSupport` and standard
   Scheme libraries (`ScmVal`, `ScmNum`, `ScmEqual`, `ScmControl`,
   `ScmRecords`, `ScmPorts`, `ScmBytevec`, `ScmHashtab`, `ScmEnums`,
   Unicode `CodePoint`/`CaseFold`/`Normalize`, `Random`, and OS primitives)
   (docs/plans/language/scheme.md, D19, M7).

   Area: Languages *)
signature SCM_PRIMS =
sig
  (* `callPrimDirect (name, args)` evaluates primitive `name` directly.

     On runtime failure, sets `ScmControl.errFlag` / `ScmControl.errVal` with
     a structured R6RS/R7RS condition object and returns `ScmVal.Void`. *)
  val callPrimDirect : string * ScmVal.scm_val list -> ScmVal.scm_val

  (* `callPrimCps (name, args, k)` evaluates primitive `name` in CPS, invoking
     `ScmControl.raiseNonContinuable` on errors. *)
  val callPrimCps : string * ScmVal.scm_val list * (ScmVal.scm_val -> unit) -> unit
end

(* Implements: SCM_PRIMS *)
structure ScmPrims :> SCM_PRIMS =
struct
  structure V = ScmVal
  structure N = ScmNum
  structure E = ScmEqual
  structure C = ScmControl
  structure R = ScmRecords
  structure P = ScmPorts
  structure B = ScmBytevec
  structure H = ScmHashtab
  structure En = ScmEnums

  fun failAssert (who : string, msg : string, irs : V.scm_val list) : V.scm_val =
    (C.setError (R.makeAssertionError (who, msg, irs)); V.Void)

  fun failRuntime (who : string, msg : string, irs : V.scm_val list) : V.scm_val =
    (C.setError (R.makeRuntimeError (who, msg, irs)); V.Void)

  fun failIo (rtd : V.rtd, who : string, msg : string, irs : V.scm_val list) : V.scm_val =
    (C.setError (R.makeIoError (rtd, who, msg, irs)); V.Void)

  fun fromNumRes (who : string, res : V.scm_val N.num_res, irs : V.scm_val list) : V.scm_val =
    case res of
      N.NumOk v => v
    | N.NumErr ("&implementation-restriction", msg) =>
        failIo (R.rtdImplRestriction, who, msg, irs)
    | N.NumErr (_, msg) => failAssert (who, msg, irs)

  fun fromNumBool (who : string, res : bool N.num_res, irs : V.scm_val list) : V.scm_val =
    case res of
      N.NumOk b => V.Bool b
    | N.NumErr (_, msg) => failAssert (who, msg, irs)

  fun fromPortRes (res : V.scm_val P.port_res) : V.scm_val =
    case res of
      P.PortOk v => v
    | P.PortErr (rtd, who, msg, irs) => failIo (rtd, who, msg, irs)

  fun fromPortUnit (res : unit P.port_res) : V.scm_val =
    case res of
      P.PortOk () => V.Void
    | P.PortErr (rtd, who, msg, irs) => failIo (rtd, who, msg, irs)

  fun fromPortBool (res : bool P.port_res) : V.scm_val =
    case res of
      P.PortOk b => V.Bool b
    | P.PortErr (rtd, who, msg, irs) => failIo (rtd, who, msg, irs)

  fun asInt (v : V.scm_val) : int option =
    case v of
      V.Fix n => SOME n
    | V.Big z => if V.fitsFixnum z then SOME (IntInf.toInt z) else NONE
    | _ => NONE

  fun asIntInf (V.Fix n) = SOME (IntInf.fromInt n)
    | asIntInf (V.Big z) = SOME z
    | asIntInf _ = NONE

  fun asEndian (V.Sym (_, "big")) = SOME B.EndianBig
    | asEndian (V.Sym (_, "little")) = SOME B.EndianLittle
    | asEndian _ = NONE

  fun endianToSym B.EndianBig = V.internSym "big"
    | endianToSym B.EndianLittle = V.internSym "little"

  fun strEq (a : int array, b : int array) : bool =
    let
      val n = Array.length a
      fun loop i =
        if i >= n then true
        else if Array.sub (a, i) = Array.sub (b, i) then loop (i + 1)
        else false
    in
      n = Array.length b andalso loop 0
    end

  fun strCmp (a : int array, b : int array) : order =
    let
      val na = Array.length a
      val nb = Array.length b
      val lim = Int.min (na, nb)
      fun loop i =
        if i >= lim then Int.compare (na, nb)
        else
          case Int.compare (Array.sub (a, i), Array.sub (b, i)) of
            EQUAL => loop (i + 1)
          | ord => ord
    in
      loop 0
    end

  fun cmpChain (pred : 'a * 'a -> bool, extract : V.scm_val -> 'a option, who : string, xs : V.scm_val list) : V.scm_val =
    let
      fun loop [] = V.Bool true
        | loop [_] = V.Bool true
        | loop (a :: (rest as b :: _)) =
            case (extract a, extract b) of
              (SOME va, SOME vb) =>
                if pred (va, vb) then loop rest
                else if List.all (Option.isSome o extract) rest then V.Bool false
                else failAssert (who, "invalid argument type", xs)
            | _ => failAssert (who, "invalid argument type", xs)
    in
      case xs of
        [a] => if Option.isSome (extract a) then V.Bool true else failAssert (who, "invalid argument type", xs)
      | _ => loop xs
    end

  fun callPrimDirect (name : string, args : V.scm_val list) : V.scm_val =
    case (name, args) of
      (* Internal compiler/runtime cells *)
      ("$box", [v]) => V.Box (ref v)
    | ("$box-ref", [V.Box r]) => !r
    | ("$box-ref", _) => failAssert ("$box-ref", "expected box", args)
    | ("$box-set!", [V.Box r, v]) => (r := v; V.Void)
    | ("$box-set!", _) => failAssert ("$box-set!", "expected box", args)
    | ("box", [v]) => V.Box (ref v)
    | ("box?", [V.Box _]) => V.Bool true
    | ("box?", [_]) => V.Bool false
    | ("unbox", [V.Box r]) => !r
    | ("unbox", _) => failAssert ("unbox", "expected box", args)
    | ("set-box!", [V.Box r, v]) => (r := v; V.Void)
    | ("set-box!", _) => failAssert ("set-box!", "expected box", args)
    | ("$uninit", []) => V.Uninit
    | ("$check-init", [V.Uninit, V.Sym (_, s)]) =>
        failRuntime ("letrec*", "attempt to reference uninitialized variable " ^ s, args)
    | ("$check-init", [V.Uninit, _]) =>
        failRuntime ("letrec*", "attempt to reference uninitialized variable", args)
    | ("$check-init", [v, _]) => v
    | ("$error", msg :: irs) =>
        let
          val m = case msg of V.Str (arr, _) => V.strToUtf8 arr | V.Sym (_, s) => s | _ => V.formatSimple msg
        in
          failRuntime ("error", m, irs)
        end
    | ("error", msg :: irs) =>
        let
          val m = case msg of V.Str (arr, _) => V.strToUtf8 arr | V.Sym (_, s) => s | _ => V.formatSimple msg
        in
          failRuntime ("error", m, irs)
        end
    | ("$case-lambda-error", _) => failAssert ("case-lambda", "no matching clause", args)
    | ("void", []) => V.Void

    (* Type predicates *)
    | ("null?", [V.Nil]) => V.Bool true
    | ("null?", [_]) => V.Bool false
    | ("pair?", [V.Pair _]) => V.Bool true
    | ("pair?", [_]) => V.Bool false
    | ("boolean?", [V.Bool _]) => V.Bool true
    | ("boolean?", [_]) => V.Bool false
    | ("char?", [V.Char _]) => V.Bool true
    | ("char?", [_]) => V.Bool false
    | ("symbol?", [V.Sym _]) => V.Bool true
    | ("symbol?", [_]) => V.Bool false
    | ("string?", [V.Str _]) => V.Bool true
    | ("string?", [_]) => V.Bool false
    | ("vector?", [V.Vec _]) => V.Bool true
    | ("vector?", [_]) => V.Bool false
    | ("bytevector?", [V.Bytevec _]) => V.Bool true
    | ("bytevector?", [_]) => V.Bool false
    | ("procedure?", [V.Proc _]) => V.Bool true
    | ("procedure?", [V.Cont _]) => V.Bool true
    | ("procedure?", [_]) => V.Bool false
    | ("number?", [v]) => V.Bool (N.isNumber v)
    | ("complex?", [v]) => V.Bool (N.isComplex v)
    | ("real?", [v]) => V.Bool (N.isReal v)
    | ("rational?", [v]) => V.Bool (N.isRational v)
    | ("integer?", [v]) => V.Bool (N.isInteger v)
    | ("real-valued?", [v]) => V.Bool (N.isRealValued v)
    | ("rational-valued?", [v]) => V.Bool (N.isRationalValued v)
    | ("integer-valued?", [v]) => V.Bool (N.isIntegerValued v)
    | ("exact?", [v]) => fromNumBool ("exact?", N.isExact v, args)
    | ("inexact?", [v]) => fromNumBool ("inexact?", N.isInexact v, args)
    | ("exact-integer?", [v]) => V.Bool (N.isExactInteger v)
    | ("fixnum?", [v]) => V.Bool (N.isFixnum v)
    | ("finite?", [v]) => fromNumBool ("finite?", N.isFinite v, args)
    | ("infinite?", [v]) => fromNumBool ("infinite?", N.isInfinite v, args)
    | ("nan?", [v]) => fromNumBool ("nan?", N.isNan v, args)
    | ("eof-object?", [V.Eof]) => V.Bool true
    | ("eof-object?", [_]) => V.Bool false
    | ("eof-object", []) => V.Eof
    | ("void?", [V.Void]) => V.Bool true
    | ("void?", [_]) => V.Bool false
    | ("promise?", [V.Promise _]) => V.Bool true
    | ("promise?", [_]) => V.Bool false
    | ("parameter?", [V.Param _]) => V.Bool true
    | ("parameter?", [_]) => V.Bool false

    (* Equivalence & booleans *)
    | ("eq?", [a, b]) => V.Bool (V.eq (a, b))
    | ("eqv?", [a, b]) => V.Bool (V.eqv (a, b))
    | ("equal?", [a, b]) => V.Bool (E.equal (a, b))
    | ("not", [V.Bool false]) => V.Bool true
    | ("not", [_]) => V.Bool false
    | ("boolean=?", xs) =>
        if List.length xs < 2 then failAssert ("boolean=?", "expected at least 2 booleans", xs)
        else cmpChain (fn (a, b) => a = b, fn V.Bool b => SOME b | _ => NONE, "boolean=?", xs)
    | ("symbol=?", xs) =>
        if List.length xs < 2 then failAssert ("symbol=?", "expected at least 2 symbols", xs)
        else cmpChain (fn (a, b) => a = b, fn V.Sym (id, _) => SOME id | _ => NONE, "symbol=?", xs)

    (* Pairs & lists *)
    | ("cons", [a, b]) => V.cons (a, b)
    | ("car", [V.Pair (ca, _, _)]) => !ca
    | ("car", _) => failAssert ("car", "expected pair", args)
    | ("cdr", [V.Pair (_, cd, _)]) => !cd
    | ("cdr", _) => failAssert ("cdr", "expected pair", args)
    | ("set-car!", [V.Pair (ca, _, true), v]) => (ca := v; V.Void)
    | ("set-car!", [V.Pair (_, _, false), _]) => failAssert ("set-car!", "cannot mutate immutable pair", args)
    | ("set-car!", _) => failAssert ("set-car!", "expected mutable pair", args)
    | ("set-cdr!", [V.Pair (_, cd, true), v]) => (cd := v; V.Void)
    | ("set-cdr!", [V.Pair (_, _, false), _]) => failAssert ("set-cdr!", "cannot mutate immutable pair", args)
    | ("set-cdr!", _) => failAssert ("set-cdr!", "expected mutable pair", args)
    | ("list", xs) => V.smlToList xs
    | ("length", [v]) =>
        (case V.listToSml v of
           SOME xs => V.Fix (List.length xs)
         | NONE => failAssert ("length", "expected proper list", args))
    | ("reverse", [v]) =>
        (case V.listToSml v of
           SOME xs => V.smlToList (List.rev xs)
         | NONE => failAssert ("reverse", "expected proper list", args))
    | ("list?", [v]) => V.Bool (Option.isSome (V.listToSml v))
    | ("append", []) => V.Nil
    | ("append", xs) =>
        let
          fun loop [last] = last
            | loop (l :: rest) =
                (case V.listToSml l of
                   NONE => failAssert ("append", "expected proper list", [l])
                 | SOME elems =>
                     let val tail = loop rest in
                       if !C.errFlag then V.Void
                       else List.foldr (fn (x, acc) => V.cons (x, acc)) tail elems
                     end)
            | loop [] = V.Nil
        in
          loop xs
        end

    (* Numeric tower *)
    | ("+", xs) => fromNumRes ("+", N.add xs, xs)
    | ("-", xs) => fromNumRes ("-", N.sub xs, xs)
    | ("*", xs) => fromNumRes ("*", N.mul xs, xs)
    | ("/", xs) => fromNumRes ("/", N.div xs, xs)
    | ("=", xs) => fromNumBool ("=", N.numEq xs, xs)
    | ("<", xs) => fromNumBool ("<", N.numLt xs, xs)
    | (">", xs) => fromNumBool (">", N.numGt xs, xs)
    | ("<=", xs) => fromNumBool ("<=", N.numLe xs, xs)
    | (">=", xs) => fromNumBool (">=", N.numGe xs, xs)
    | ("zero?", [v]) => fromNumBool ("zero?", N.isZero v, args)
    | ("positive?", [v]) => fromNumBool ("positive?", N.isPositive v, args)
    | ("negative?", [v]) => fromNumBool ("negative?", N.isNegative v, args)
    | ("even?", [v]) => fromNumBool ("even?", N.isEven v, args)
    | ("odd?", [v]) => fromNumBool ("odd?", N.isOdd v, args)
    | ("abs", [v]) => fromNumRes ("abs", N.abs v, args)
    | ("square", [v]) => fromNumRes ("square", N.square v, args)
    | ("min", xs) => fromNumRes ("min", N.min xs, xs)
    | ("max", xs) => fromNumRes ("max", N.max xs, xs)
    | ("gcd", xs) => fromNumRes ("gcd", N.gcd xs, xs)
    | ("lcm", xs) => fromNumRes ("lcm", N.lcm xs, xs)
    | ("expt", [a, b]) => fromNumRes ("expt", N.expt (a, b), args)
    | ("quotient", [a, b]) => fromNumRes ("quotient", N.quotient (a, b), args)
    | ("remainder", [a, b]) => fromNumRes ("remainder", N.remainder (a, b), args)
    | ("modulo", [a, b]) => fromNumRes ("modulo", N.modulo (a, b), args)
    | ("div", [a, b]) =>
        (case N.divAndMod (a, b) of
           N.NumOk (q, _) => q
         | N.NumErr (t, m) => fromNumRes ("div", N.NumErr (t, m), args))
    | ("mod", [a, b]) =>
        (case N.divAndMod (a, b) of
           N.NumOk (_, r) => r
         | N.NumErr (t, m) => fromNumRes ("mod", N.NumErr (t, m), args))
    | ("div-and-mod", [a, b]) =>
        (case N.divAndMod (a, b) of
           N.NumOk (q, r) => V.MultiVal (Vector.fromList [q, r])
         | N.NumErr (t, m) => fromNumRes ("div-and-mod", N.NumErr (t, m), args))
    | ("div0", [a, b]) =>
        (case N.div0AndMod0 (a, b) of
           N.NumOk (q, _) => q
         | N.NumErr (t, m) => fromNumRes ("div0", N.NumErr (t, m), args))
    | ("mod0", [a, b]) =>
        (case N.div0AndMod0 (a, b) of
           N.NumOk (_, r) => r
         | N.NumErr (t, m) => fromNumRes ("mod0", N.NumErr (t, m), args))
    | ("div0-and-mod0", [a, b]) =>
        (case N.div0AndMod0 (a, b) of
           N.NumOk (q, r) => V.MultiVal (Vector.fromList [q, r])
         | N.NumErr (t, m) => fromNumRes ("div0-and-mod0", N.NumErr (t, m), args))
    | ("floor/", [a, b]) =>
        (case N.floorDiv (a, b) of
           N.NumOk (q, r) => V.MultiVal (Vector.fromList [q, r])
         | N.NumErr (t, m) => fromNumRes ("floor/", N.NumErr (t, m), args))
    | ("floor-quotient", [a, b]) =>
        (case N.floorDiv (a, b) of
           N.NumOk (q, _) => q
         | N.NumErr (t, m) => fromNumRes ("floor-quotient", N.NumErr (t, m), args))
    | ("floor-remainder", [a, b]) =>
        (case N.floorDiv (a, b) of
           N.NumOk (_, r) => r
         | N.NumErr (t, m) => fromNumRes ("floor-remainder", N.NumErr (t, m), args))
    | ("truncate/", [a, b]) =>
        (case N.truncateDiv (a, b) of
           N.NumOk (q, r) => V.MultiVal (Vector.fromList [q, r])
         | N.NumErr (t, m) => fromNumRes ("truncate/", N.NumErr (t, m), args))
    | ("truncate-quotient", [a, b]) =>
        (case N.truncateDiv (a, b) of
           N.NumOk (q, _) => q
         | N.NumErr (t, m) => fromNumRes ("truncate-quotient", N.NumErr (t, m), args))
    | ("truncate-remainder", [a, b]) =>
        (case N.truncateDiv (a, b) of
           N.NumOk (_, r) => r
         | N.NumErr (t, m) => fromNumRes ("truncate-remainder", N.NumErr (t, m), args))
    | ("exact-integer-sqrt", [v]) =>
        (case N.exactIntegerSqrt v of
           N.NumOk (s, r) => V.MultiVal (Vector.fromList [s, r])
         | N.NumErr (t, m) => fromNumRes ("exact-integer-sqrt", N.NumErr (t, m), args))
    | ("numerator", [v]) => fromNumRes ("numerator", N.numerator v, args)
    | ("denominator", [v]) => fromNumRes ("denominator", N.denominator v, args)
    | ("floor", [v]) => fromNumRes ("floor", N.floor v, args)
    | ("ceiling", [v]) => fromNumRes ("ceiling", N.ceiling v, args)
    | ("truncate", [v]) => fromNumRes ("truncate", N.truncate v, args)
    | ("round", [v]) => fromNumRes ("round", N.round v, args)
    | ("rationalize", [x, y]) => fromNumRes ("rationalize", N.rationalize (x, y), args)
    | ("exact", [v]) => fromNumRes ("exact", N.toExact v, args)
    | ("inexact->exact", [v]) => fromNumRes ("inexact->exact", N.toExact v, args)
    | ("inexact", [v]) => fromNumRes ("inexact", N.toInexact v, args)
    | ("exact->inexact", [v]) => fromNumRes ("exact->inexact", N.toInexact v, args)
    | ("make-rectangular", [a, b]) => fromNumRes ("make-rectangular", N.makeRectangular (a, b), args)
    | ("make-polar", [a, b]) => fromNumRes ("make-polar", N.makePolar (a, b), args)
    | ("real-part", [v]) => fromNumRes ("real-part", N.realPart v, args)
    | ("imag-part", [v]) => fromNumRes ("imag-part", N.imagPart v, args)
    | ("magnitude", [v]) => fromNumRes ("magnitude", N.magnitude v, args)
    | ("angle", [v]) => fromNumRes ("angle", N.angle v, args)
    | ("exp", [v]) => fromNumRes ("exp", N.exp v, args)
    | ("log", [v]) => fromNumRes ("log", N.log v, args)
    | ("log", [z, b]) => fromNumRes ("log", N.logBase (z, b), args)
    | ("sqrt", [v]) => fromNumRes ("sqrt", N.sqrt v, args)
    | ("sin", [v]) => fromNumRes ("sin", N.sin v, args)
    | ("cos", [v]) => fromNumRes ("cos", N.cos v, args)
    | ("tan", [v]) => fromNumRes ("tan", N.tan v, args)
    | ("asin", [v]) => fromNumRes ("asin", N.asin v, args)
    | ("acos", [v]) => fromNumRes ("acos", N.acos v, args)
    | ("atan", [v]) => fromNumRes ("atan", N.atan1 v, args)
    | ("atan", [y, x]) => fromNumRes ("atan", N.atan2 (y, x), args)
    | ("number->string", [v]) =>
        (case N.numberToString (v, 10) of
           N.NumOk s => V.makeStr (s, true)
         | N.NumErr (_, m) => failAssert ("number->string", m, args))
    | ("number->string", [v, r]) =>
        (case asInt r of
           SOME rad =>
             (case N.numberToString (v, rad) of
                N.NumOk s => V.makeStr (s, true)
              | N.NumErr (_, m) => failAssert ("number->string", m, args))
         | NONE => failAssert ("number->string", "expected exact integer radix", args))
    | ("string->number", [V.Str (arr, _)]) =>
        (case N.stringToNumber (V.strToUtf8 arr, 10) of
           SOME v => v
         | NONE => V.Bool false)
    | ("string->number", [V.Str (arr, _), r]) =>
        (case asInt r of
           SOME rad =>
             if rad = 2 orelse rad = 8 orelse rad = 10 orelse rad = 16 then
               case N.stringToNumber (V.strToUtf8 arr, rad) of
                 SOME v => v
               | NONE => V.Bool false
             else failAssert ("string->number", "invalid radix", args)
         | NONE => failAssert ("string->number", "expected integer radix", args))

    (* Fixnums *)
    | ("fixnum-width", []) => V.Fix V.fixnumWidth
    | ("least-fixnum", []) => V.intInfToVal V.fixMin
    | ("greatest-fixnum", []) => V.intInfToVal V.fixMax
    | ("fx+", [a, b]) => fromNumRes ("fx+", N.fxAdd (a, b), args)
    | ("fx-", [a, b]) => fromNumRes ("fx-", N.fxSub (a, b), args)
    | ("fx*", [a, b]) => fromNumRes ("fx*", N.fxMul (a, b), args)
    | ("fxdiv", [a, b]) => fromNumRes ("fxdiv", N.fxDiv (a, b), args)
    | ("fxmod", [a, b]) => fromNumRes ("fxmod", N.fxMod (a, b), args)
    | ("fxdiv0", [a, b]) => fromNumRes ("fxdiv0", N.fxDiv0 (a, b), args)
    | ("fxmod0", [a, b]) => fromNumRes ("fxmod0", N.fxMod0 (a, b), args)
    | ("fx=?", xs) => if List.all N.isFixnum xs then fromNumBool ("fx=?", N.numEq xs, xs) else failAssert ("fx=?", "expected fixnums", xs)
    | ("fx<?", xs) => if List.all N.isFixnum xs then fromNumBool ("fx<?", N.numLt xs, xs) else failAssert ("fx<?", "expected fixnums", xs)
    | ("fx>?", xs) => if List.all N.isFixnum xs then fromNumBool ("fx>?", N.numGt xs, xs) else failAssert ("fx>?", "expected fixnums", xs)
    | ("fx<=?", xs) => if List.all N.isFixnum xs then fromNumBool ("fx<=?", N.numLe xs, xs) else failAssert ("fx<=?", "expected fixnums", xs)
    | ("fx>=?", xs) => if List.all N.isFixnum xs then fromNumBool ("fx>=?", N.numGe xs, xs) else failAssert ("fx>=?", "expected fixnums", xs)
    | ("fxnot", [a]) => fromNumRes ("fxnot", N.fxNot a, args)
    | ("fxand", xs) => fromNumRes ("fxand", N.fxAnd xs, xs)
    | ("fxior", xs) => fromNumRes ("fxior", N.fxIor xs, xs)
    | ("fxxor", xs) => fromNumRes ("fxxor", N.fxXor xs, xs)
    | ("fxif", [a, b, c]) => fromNumRes ("fxif", N.fxIf (a, b, c), args)
    | ("fxbit-count", [a]) => fromNumRes ("fxbit-count", N.fxBitCount a, args)
    | ("fxlength", [a]) => fromNumRes ("fxlength", N.fxLength a, args)
    | ("fxfirst-bit-set", [a]) => fromNumRes ("fxfirst-bit-set", N.fxFirstBitSet a, args)
    | ("fxbit-set?", [a, b]) => fromNumRes ("fxbit-set?", N.fxBitSetP (a, b), args)
    | ("fxcopy-bit", [a, b, c]) => fromNumRes ("fxcopy-bit", N.fxCopyBit (a, b, c), args)
    | ("fxbit-field", [a, b, c]) => fromNumRes ("fxbit-field", N.fxBitField (a, b, c), args)
    | ("fxcopy-bit-field", [a, b, c, d]) => fromNumRes ("fxcopy-bit-field", N.fxCopyBitField (a, b, c, d), args)
    | ("fxarithmetic-shift", [a, b]) => fromNumRes ("fxarithmetic-shift", N.fxArithmeticShift (a, b), args)
    | ("fxarithmetic-shift-left", [a, b]) => fromNumRes ("fxarithmetic-shift-left", N.fxArithmeticShiftLeft (a, b), args)
    | ("fxarithmetic-shift-right", [a, b]) => fromNumRes ("fxarithmetic-shift-right", N.fxArithmeticShiftRight (a, b), args)
    | ("fxrotate-bit-field", [a, b, c, d]) => fromNumRes ("fxrotate-bit-field", N.fxRotateBitField (a, b, c, d), args)
    | ("fxreverse-bit-field", [a, b, c]) => fromNumRes ("fxreverse-bit-field", N.fxReverseBitField (a, b, c), args)

    (* Bitwise *)
    | ("bitwise-not", [a]) => fromNumRes ("bitwise-not", N.bitwiseNot a, args)
    | ("bitwise-and", xs) => fromNumRes ("bitwise-and", N.bitwiseAnd xs, xs)
    | ("bitwise-ior", xs) => fromNumRes ("bitwise-ior", N.bitwiseIor xs, xs)
    | ("bitwise-xor", xs) => fromNumRes ("bitwise-xor", N.bitwiseXor xs, xs)
    | ("bitwise-if", [a, b, c]) => fromNumRes ("bitwise-if", N.bitwiseIf (a, b, c), args)
    | ("bitwise-bit-count", [a]) => fromNumRes ("bitwise-bit-count", N.bitwiseBitCount a, args)
    | ("bitwise-length", [a]) => fromNumRes ("bitwise-length", N.bitwiseLength a, args)
    | ("bitwise-first-bit-set", [a]) => fromNumRes ("bitwise-first-bit-set", N.bitwiseFirstBitSet a, args)
    | ("bitwise-bit-set?", [a, b]) => fromNumRes ("bitwise-bit-set?", N.bitwiseBitSetP (a, b), args)
    | ("bitwise-copy-bit", [a, b, c]) => fromNumRes ("bitwise-copy-bit", N.bitwiseCopyBit (a, b, c), args)
    | ("bitwise-bit-field", [a, b, c]) => fromNumRes ("bitwise-bit-field", N.bitwiseBitField (a, b, c), args)
    | ("bitwise-copy-bit-field", [a, b, c, d]) => fromNumRes ("bitwise-copy-bit-field", N.bitwiseCopyBitField (a, b, c, d), args)
    | ("bitwise-arithmetic-shift", [a, b]) => fromNumRes ("bitwise-arithmetic-shift", N.bitwiseArithmeticShift (a, b), args)
    | ("bitwise-arithmetic-shift-left", [a, b]) =>
        (case asIntInf b of
           SOME z => if IntInf.< (z, IntInf.fromInt 0) then failAssert ("bitwise-arithmetic-shift-left", "negative shift", args)
                     else fromNumRes ("bitwise-arithmetic-shift-left", N.bitwiseArithmeticShift (a, b), args)
         | NONE => failAssert ("bitwise-arithmetic-shift-left", "expected exact integer", args))
    | ("bitwise-arithmetic-shift-right", [a, b]) =>
        (case asIntInf b of
           SOME z => if IntInf.< (z, IntInf.fromInt 0) then failAssert ("bitwise-arithmetic-shift-right", "negative shift", args)
                     else fromNumRes ("bitwise-arithmetic-shift-right", N.bitwiseArithmeticShift (a, V.intInfToVal (IntInf.~ z)), args)
         | NONE => failAssert ("bitwise-arithmetic-shift-right", "expected exact integer", args))
    | ("bitwise-rotate-bit-field", [a, b, c, d]) => fromNumRes ("bitwise-rotate-bit-field", N.bitwiseRotateBitField (a, b, c, d), args)
    | ("bitwise-reverse-bit-field", [a, b, c]) => fromNumRes ("bitwise-reverse-bit-field", N.bitwiseReverseBitField (a, b, c), args)

    (* Characters & Unicode *)
    | ("char->integer", [V.Char c]) => V.Fix c
    | ("char->integer", _) => failAssert ("char->integer", "expected character", args)
    | ("integer->char", [v]) =>
        (case asInt v of
           SOME c => if Utf8.isScalar c then V.Char c
                     else failAssert ("integer->char", "integer out of Unicode scalar range", args)
         | NONE => failAssert ("integer->char", "expected Unicode scalar integer", args))
    | ("char=?", xs) => cmpChain (fn (a, b) => a = b, fn V.Char c => SOME c | _ => NONE, "char=?", xs)
    | ("char<?", xs) => cmpChain (fn (a, b) => a < b, fn V.Char c => SOME c | _ => NONE, "char<?", xs)
    | ("char>?", xs) => cmpChain (fn (a, b) => a > b, fn V.Char c => SOME c | _ => NONE, "char>?", xs)
    | ("char<=?", xs) => cmpChain (fn (a, b) => a <= b, fn V.Char c => SOME c | _ => NONE, "char<=?", xs)
    | ("char>=?", xs) => cmpChain (fn (a, b) => a >= b, fn V.Char c => SOME c | _ => NONE, "char>=?", xs)
    | ("char-upcase", [V.Char c]) => V.Char (CodePoint.toUpper c)
    | ("char-downcase", [V.Char c]) => V.Char (CodePoint.toLower c)
    | ("char-titlecase", [V.Char c]) => V.Char (CodePoint.toTitle c)
    | ("char-foldcase", [V.Char c]) => V.Char (CaseFold.foldCodePoint c)
    | ("char-alphabetic?", [V.Char c]) =>
        V.Bool (CodePoint.major (CodePoint.category c) = CodePoint.Letter)
    | ("char-numeric?", [V.Char c]) =>
        V.Bool (CodePoint.category c = CodePoint.DecimalNumber)
    | ("char-whitespace?", [V.Char c]) =>
        V.Bool (c = 9 orelse c = 10 orelse c = 11 orelse c = 12 orelse c = 13
                orelse c = 32 orelse c = 0x85
                orelse (case CodePoint.category c of
                          CodePoint.SpaceSeparator => true
                        | CodePoint.LineSeparator => true
                        | CodePoint.ParagraphSeparator => true
                        | _ => false))
    | ("char-upper-case?", [V.Char c]) =>
        V.Bool (CodePoint.category c = CodePoint.UppercaseLetter)
    | ("char-lower-case?", [V.Char c]) =>
        V.Bool (CodePoint.category c = CodePoint.LowercaseLetter)
    | ("char-title-case?", [V.Char c]) =>
        V.Bool (CodePoint.category c = CodePoint.TitlecaseLetter)
    | ("digit-value", [V.Char c]) =>
        if c >= 48 andalso c <= 57 then V.Fix (c - 48) else V.Bool false

    (* Strings & Symbols *)
    | ("make-string", [k]) =>
        (case asInt k of
           SOME n => if n < 0 then failAssert ("make-string", "negative length", args)
                     else V.Str (Array.array (n, 32), true)
         | NONE => failAssert ("make-string", "expected non-negative integer", args))
    | ("make-string", [k, V.Char c]) =>
        (case asInt k of
           SOME n => if n < 0 then failAssert ("make-string", "negative length", args)
                     else V.Str (Array.array (n, c), true)
         | NONE => failAssert ("make-string", "expected non-negative integer", args))
    | ("string-length", [V.Str (arr, _)]) => V.Fix (Array.length arr)
    | ("string-length", _) => failAssert ("string-length", "expected string", args)
    | ("string-ref", [V.Str (arr, _), idx]) =>
        (case asInt idx of
           SOME i => if i < 0 orelse i >= Array.length arr then failAssert ("string-ref", "index out of range", args)
                     else V.Char (Array.sub (arr, i))
         | NONE => failAssert ("string-ref", "expected integer index", args))
    | ("string-set!", [V.Str (arr, true), idx, V.Char c]) =>
        (case asInt idx of
           SOME i => if i < 0 orelse i >= Array.length arr then failAssert ("string-set!", "index out of range", args)
                     else (Array.update (arr, i, c); V.Void)
         | NONE => failAssert ("string-set!", "expected integer index", args))
    | ("string-set!", [V.Str (_, false), _, _]) => failAssert ("string-set!", "cannot mutate immutable string", args)
    | ("string=?", xs) => cmpChain (strEq, fn V.Str (a, _) => SOME a | _ => NONE, "string=?", xs)
    | ("string<?", xs) => cmpChain (fn (a, b) => strCmp (a, b) = LESS, fn V.Str (a, _) => SOME a | _ => NONE, "string<?", xs)
    | ("string>?", xs) => cmpChain (fn (a, b) => strCmp (a, b) = GREATER, fn V.Str (a, _) => SOME a | _ => NONE, "string>?", xs)
    | ("string<=?", xs) => cmpChain (fn (a, b) => strCmp (a, b) <> GREATER, fn V.Str (a, _) => SOME a | _ => NONE, "string<=?", xs)
    | ("string>=?", xs) => cmpChain (fn (a, b) => strCmp (a, b) <> LESS, fn V.Str (a, _) => SOME a | _ => NONE, "string>=?", xs)
    | ("string-ci=?", xs) =>
        cmpChain (fn (a, b) => CaseFold.equalCI (V.strToUtf8 a, V.strToUtf8 b), fn V.Str (a, _) => SOME a | _ => NONE, "string-ci=?", xs)
    | ("string-upcase", [V.Str (arr, _)]) => V.makeStr (CaseFold.toUpperString (V.strToUtf8 arr), true)
    | ("string-downcase", [V.Str (arr, _)]) => V.makeStr (CaseFold.toLowerString (V.strToUtf8 arr), true)
    | ("string-titlecase", [V.Str (arr, _)]) => V.makeStr (CaseFold.toTitleString (V.strToUtf8 arr), true)
    | ("string-foldcase", [V.Str (arr, _)]) => V.makeStr (CaseFold.foldString (V.strToUtf8 arr), true)
    | ("string-normalize-nfd", [V.Str (arr, _)]) => V.makeStr (Normalize.nfd (V.strToUtf8 arr), true)
    | ("string-normalize-nfkd", [V.Str (arr, _)]) => V.makeStr (Normalize.nfd (V.strToUtf8 arr), true)
    | ("string-normalize-nfc", [V.Str (arr, _)]) => V.makeStr (Normalize.nfc (V.strToUtf8 arr), true)
    | ("string-normalize-nfkc", [V.Str (arr, _)]) => V.makeStr (Normalize.nfc (V.strToUtf8 arr), true)
    | ("string-append", xs) =>
        let
          fun collect ([], acc) =
                let
                  val total = List.foldl (fn (a, s) => s + Array.length a) 0 acc
                  val out = Array.array (total, 0)
                  fun copy ([], _) = ()
                    | copy (a :: rest, pos) =
                        (Array.copy {src = a, dst = out, di = pos};
                         copy (rest, pos + Array.length a))
                in
                  copy (List.rev acc, 0);
                  V.Str (out, true)
                end
            | collect (V.Str (a, _) :: rest, acc) = collect (rest, a :: acc)
            | collect _ = failAssert ("string-append", "expected strings", args)
        in
          collect (xs, [])
        end
    | ("substring", [V.Str (arr, _), st, sp]) =>
        (case (asInt st, asInt sp) of
           (SOME i, SOME j) =>
             if i < 0 orelse j < i orelse j > Array.length arr then
               failAssert ("substring", "bounds out of range", args)
             else
               V.Str (Array.tabulate (j - i, fn k => Array.sub (arr, i + k)), true)
         | _ => failAssert ("substring", "expected integer bounds", args))
    | ("symbol->string", [V.Sym (_, s)]) => V.makeStr (s, false)
    | ("symbol->string", _) => failAssert ("symbol->string", "expected symbol", args)
    | ("string->symbol", [V.Str (arr, _)]) => V.internSym (V.strToUtf8 arr)
    | ("string->symbol", _) => failAssert ("string->symbol", "expected string", args)
    | ("symbol-hash", [V.Sym (_, s)]) => V.Fix (H.symbolHash s)
    | ("string-hash", [V.Str (arr, _)]) => V.Fix (H.stringHash arr)
    | ("string-ci-hash", [V.Str (arr, _)]) => V.Fix (H.stringCiHash arr)
    | ("equal-hash", [v]) => V.Fix (H.equalHash v)

    (* Vectors *)
    | ("make-vector", [k]) =>
        (case asInt k of
           SOME n => if n < 0 then failAssert ("make-vector", "negative length", args)
                     else V.Vec (Array.array (n, V.Void), true)
         | NONE => failAssert ("make-vector", "expected non-negative integer", args))
    | ("make-vector", [k, fill]) =>
        (case asInt k of
           SOME n => if n < 0 then failAssert ("make-vector", "negative length", args)
                     else V.Vec (Array.array (n, fill), true)
         | NONE => failAssert ("make-vector", "expected non-negative integer", args))
    | ("vector", xs) => V.Vec (Array.fromList xs, true)
    | ("vector-length", [V.Vec (arr, _)]) => V.Fix (Array.length arr)
    | ("vector-length", _) => failAssert ("vector-length", "expected vector", args)
    | ("vector-ref", [V.Vec (arr, _), idx]) =>
        (case asInt idx of
           SOME i => if i < 0 orelse i >= Array.length arr then failAssert ("vector-ref", "index out of range", args)
                     else Array.sub (arr, i)
         | NONE => failAssert ("vector-ref", "expected integer index", args))
    | ("vector-set!", [V.Vec (arr, true), idx, v]) =>
        (case asInt idx of
           SOME i => if i < 0 orelse i >= Array.length arr then failAssert ("vector-set!", "index out of range", args)
                     else (Array.update (arr, i, v); V.Void)
         | NONE => failAssert ("vector-set!", "expected integer index", args))
    | ("vector-set!", [V.Vec (_, false), _, _]) => failAssert ("vector-set!", "cannot mutate immutable vector", args)

    (* Bytevectors *)
    | ("native-endianness", []) => endianToSym (B.nativeEndianness ())
    | ("make-bytevector", [k]) =>
        (case asInt k of
           SOME n => (case B.makeBytevector (n, 0) of B.BvOk v => v | B.BvErr m => failAssert ("make-bytevector", m, args))
         | NONE => failAssert ("make-bytevector", "expected non-negative integer", args))
    | ("make-bytevector", [k, fill]) =>
        (case (asInt k, asInt fill) of
           (SOME n, SOME f) => (case B.makeBytevector (n, f) of B.BvOk v => v | B.BvErr m => failAssert ("make-bytevector", m, args))
         | _ => failAssert ("make-bytevector", "expected integer arguments", args))
    | ("bytevector-length", [bv]) =>
        (case B.length bv of B.BvOk n => V.Fix n | B.BvErr m => failAssert ("bytevector-length", m, args))
    | ("bytevector=?", [a, b]) =>
        (case B.equal (a, b) of B.BvOk eq => V.Bool eq | B.BvErr m => failAssert ("bytevector=?", m, args))
    | ("bytevector-u8-ref", [bv, idx]) =>
        (case asInt idx of
           SOME i => (case B.u8Ref (bv, i) of B.BvOk b => V.Fix b | B.BvErr m => failAssert ("bytevector-u8-ref", m, args))
         | NONE => failAssert ("bytevector-u8-ref", "expected integer index", args))
    | ("bytevector-u8-set!", [bv, idx, b]) =>
        (case (asInt idx, asInt b) of
           (SOME i, SOME v) => (case B.u8Set (bv, i, v) of B.BvOk () => V.Void | B.BvErr m => failAssert ("bytevector-u8-set!", m, args))
         | _ => failAssert ("bytevector-u8-set!", "expected integer arguments", args))
    | ("bytevector-s8-ref", [bv, idx]) =>
        (case asInt idx of
           SOME i => (case B.s8Ref (bv, i) of B.BvOk b => V.Fix b | B.BvErr m => failAssert ("bytevector-s8-ref", m, args))
         | NONE => failAssert ("bytevector-s8-ref", "expected integer index", args))
    | ("bytevector-s8-set!", [bv, idx, b]) =>
        (case (asInt idx, asInt b) of
           (SOME i, SOME v) => (case B.s8Set (bv, i, v) of B.BvOk () => V.Void | B.BvErr m => failAssert ("bytevector-s8-set!", m, args))
         | _ => failAssert ("bytevector-s8-set!", "expected integer arguments", args))
    | ("bytevector-copy", [bv]) =>
        (case B.length bv of
           B.BvOk n => (case B.copy (bv, 0, n) of B.BvOk r => r | B.BvErr m => failAssert ("bytevector-copy", m, args))
         | B.BvErr m => failAssert ("bytevector-copy", m, args))
    | ("bytevector-copy", [bv, st]) =>
        (case (B.length bv, asInt st) of
           (B.BvOk n, SOME i) => (case B.copy (bv, i, n) of B.BvOk r => r | B.BvErr m => failAssert ("bytevector-copy", m, args))
         | (B.BvErr m, _) => failAssert ("bytevector-copy", m, args)
         | _ => failAssert ("bytevector-copy", "expected integer start", args))
    | ("bytevector-copy", [bv, st, sp]) =>
        (case (asInt st, asInt sp) of
           (SOME i, SOME j) => (case B.copy (bv, i, j) of B.BvOk r => r | B.BvErr m => failAssert ("bytevector-copy", m, args))
         | _ => failAssert ("bytevector-copy", "expected integer bounds", args))
    | ("string->utf8", [V.Str (arr, _)]) => B.stringToUtf8 arr
    | ("utf8->string", [bv]) =>
        (case B.length bv of
           B.BvOk n => (case B.utf8ToString (bv, 0, n) of B.BvOk s => s | B.BvErr m => failAssert ("utf8->string", m, args))
         | B.BvErr m => failAssert ("utf8->string", m, args))

    (* Hash tables *)
    | ("make-eq-hashtable", []) => H.makeEqHashtable NONE
    | ("make-eq-hashtable", [k]) =>
        (case asInt k of
           SOME n => H.makeEqHashtable (SOME n)
         | NONE => failAssert ("make-eq-hashtable", "expected integer capacity", args))
    | ("make-eqv-hashtable", []) => H.makeEqvHashtable NONE
    | ("make-eqv-hashtable", [k]) =>
        (case asInt k of
           SOME n => H.makeEqvHashtable (SOME n)
         | NONE => failAssert ("make-eqv-hashtable", "expected integer capacity", args))
    | ("make-hashtable", [V.Proc hf, V.Proc eqf]) => H.makeGenericHashtable (hf, eqf, NONE)
    | ("make-hashtable", [V.Proc hf, V.Proc eqf, k]) =>
        (case asInt k of
           SOME n => H.makeGenericHashtable (hf, eqf, SOME n)
         | NONE => failAssert ("make-hashtable", "expected integer capacity", args))
    | ("hashtable?", [v]) => V.Bool (H.isHashtable v)
    | ("hashtable-size", [ht]) =>
        (case H.hashtableSize ht of H.HtOk n => V.Fix n | H.HtErr m => failAssert ("hashtable-size", m, args))
    | ("hashtable-mutable?", [ht]) =>
        (case H.isHashtableMutable ht of H.HtOk b => V.Bool b | H.HtErr m => failAssert ("hashtable-mutable?", m, args))
    | ("hashtable-copy", [ht]) =>
        (case H.hashtableCopy (ht, false) of H.HtOk v => v | H.HtErr m => failAssert ("hashtable-copy", m, args))
    | ("hashtable-copy", [ht, V.Bool mut]) =>
        (case H.hashtableCopy (ht, mut) of H.HtOk v => v | H.HtErr m => failAssert ("hashtable-copy", m, args))
    | ("hashtable-clear!", [ht]) =>
        (case H.hashtableClear (ht, NONE) of H.HtOk () => V.Void | H.HtErr m => failAssert ("hashtable-clear!", m, args))
    | ("hashtable-clear!", [ht, k]) =>
        (case asInt k of
           SOME n => (case H.hashtableClear (ht, SOME n) of H.HtOk () => V.Void | H.HtErr m => failAssert ("hashtable-clear!", m, args))
         | NONE => failAssert ("hashtable-clear!", "expected integer capacity", args))
    | ("hashtable-keys", [ht]) =>
        (case H.hashtableKeys ht of H.HtOk v => v | H.HtErr m => failAssert ("hashtable-keys", m, args))
    | ("hashtable-entries", [ht]) =>
        (case H.hashtableEntries ht of
           H.HtOk (ks, vs) => V.MultiVal (Vector.fromList [ks, vs])
         | H.HtErr m => failAssert ("hashtable-entries", m, args))

    (* Ports & I/O *)
    | ("port?", [v]) => V.Bool (P.isPort v)
    | ("input-port?", [v]) => V.Bool (P.isInputPort v)
    | ("output-port?", [v]) => V.Bool (P.isOutputPort v)
    | ("binary-port?", [v]) => V.Bool (P.isBinaryPort v)
    | ("textual-port?", [v]) => V.Bool (P.isTextualPort v)
    | ("input-port-open?", [p]) =>
        if not (P.isPort p) then failAssert ("input-port-open?", "expected port", args)
        else if not (P.isInputPort p) then V.Bool false
        else (case P.isPortClosed p of P.PortOk closed => V.Bool (not closed) | P.PortErr (rtd, who, msg, irs) => failIo (rtd, who, msg, irs))
    | ("output-port-open?", [p]) =>
        if not (P.isPort p) then failAssert ("output-port-open?", "expected port", args)
        else if not (P.isOutputPort p) then V.Bool false
        else (case P.isPortClosed p of P.PortOk closed => V.Bool (not closed) | P.PortErr (rtd, who, msg, irs) => failIo (rtd, who, msg, irs))
    | ("current-input-port", []) => !P.currentInputPort
    | ("current-output-port", []) => !P.currentOutputPort
    | ("current-error-port", []) => !P.currentErrorPort
    | ("%set-current-input-port!", [p]) =>
        if P.isInputPort p then (P.currentInputPort := p; V.Void)
        else failAssert ("%set-current-input-port!", "expected input port", args)
    | ("%set-current-output-port!", [p]) =>
        if P.isOutputPort p then (P.currentOutputPort := p; V.Void)
        else failAssert ("%set-current-output-port!", "expected output port", args)
    | ("%transcript-on", [V.Str (arr, _)]) => fromPortUnit (P.transcriptOn (V.strToUtf8 arr))
    | ("%transcript-on", _) => failAssert ("%transcript-on", "expected filename string", args)
    | ("%transcript-off", []) => (P.transcriptOff (); V.Void)
    | ("%transcript-off", _) => failAssert ("%transcript-off", "expected 0 arguments", args)
    | ("close-port", [p]) => fromPortUnit (P.closePort p)
    | ("close-input-port", [p]) =>
        if P.isInputPort p then fromPortUnit (P.closePort p)
        else failAssert ("close-input-port", "expected input port", args)
    | ("close-output-port", [p]) =>
        if P.isOutputPort p then fromPortUnit (P.closePort p)
        else failAssert ("close-output-port", "expected output port", args)
    | ("open-input-file", [V.Str (arr, _)]) =>
        fromPortRes (P.openFileInputPort (V.strToUtf8 arr, [], V.BufBlock, SOME P.nativeTranscoder))
    | ("open-output-file", [V.Str (arr, _)]) =>
        fromPortRes (P.openFileOutputPort (V.strToUtf8 arr, ["no-fail"], V.BufBlock, SOME P.nativeTranscoder))
    | ("open-binary-input-file", [V.Str (arr, _)]) =>
        fromPortRes (P.openFileInputPort (V.strToUtf8 arr, [], V.BufBlock, NONE))
    | ("open-binary-output-file", [V.Str (arr, _)]) =>
        fromPortRes (P.openFileOutputPort (V.strToUtf8 arr, ["no-fail"], V.BufBlock, NONE))
    | ("flush-output-port", []) => fromPortUnit (P.flushOutputPort (!P.currentOutputPort))
    | ("flush-output-port", [p]) => fromPortUnit (P.flushOutputPort p)
    | ("get-u8", [p]) => fromPortRes (P.getU8 p)
    | ("read-u8", []) => fromPortRes (P.getU8 (!P.currentInputPort))
    | ("read-u8", [p]) => fromPortRes (P.getU8 p)
    | ("lookahead-u8", [p]) => fromPortRes (P.lookaheadU8 p)
    | ("peek-u8", []) => fromPortRes (P.lookaheadU8 (!P.currentInputPort))
    | ("peek-u8", [p]) => fromPortRes (P.lookaheadU8 p)
    | ("u8-ready?", []) => fromPortBool (P.isU8Ready (!P.currentInputPort))
    | ("u8-ready?", [p]) => fromPortBool (P.isU8Ready p)
    | ("put-u8", [p, b]) =>
        (case asInt b of
           SOME v => fromPortUnit (P.putU8 (p, v))
         | NONE => failAssert ("put-u8", "expected octet", args))
    | ("write-u8", [b]) =>
        (case asInt b of
           SOME v => fromPortUnit (P.putU8 (!P.currentOutputPort, v))
         | NONE => failAssert ("write-u8", "expected octet", args))
    | ("write-u8", [b, p]) =>
        (case asInt b of
           SOME v => fromPortUnit (P.putU8 (p, v))
         | NONE => failAssert ("write-u8", "expected octet", args))
    | ("get-char", [p]) => fromPortRes (P.getChar p)
    | ("read-char", []) => fromPortRes (P.getChar (!P.currentInputPort))
    | ("read-char", [p]) => fromPortRes (P.getChar p)
    | ("lookahead-char", [p]) => fromPortRes (P.lookaheadChar p)
    | ("peek-char", []) => fromPortRes (P.lookaheadChar (!P.currentInputPort))
    | ("peek-char", [p]) => fromPortRes (P.lookaheadChar p)
    | ("char-ready?", []) => fromPortBool (P.isCharReady (!P.currentInputPort))
    | ("char-ready?", [p]) => fromPortBool (P.isCharReady p)
    | ("put-char", [p, V.Char c]) => fromPortUnit (P.putChar (p, c))
    | ("write-char", [V.Char c]) => fromPortUnit (P.putChar (!P.currentOutputPort, c))
    | ("write-char", [V.Char c, p]) => fromPortUnit (P.putChar (p, c))
    | ("newline", []) => fromPortUnit (P.putChar (!P.currentOutputPort, 10))
    | ("newline", [p]) => fromPortUnit (P.putChar (p, 10))
    | ("write", [v]) => fromPortUnit (P.writeValue (P.ModeWrite, v, !P.currentOutputPort))
    | ("write", [v, p]) => fromPortUnit (P.writeValue (P.ModeWrite, v, p))
    | ("write-shared", [v]) => fromPortUnit (P.writeValue (P.ModeWriteShared, v, !P.currentOutputPort))
    | ("write-shared", [v, p]) => fromPortUnit (P.writeValue (P.ModeWriteShared, v, p))
    | ("write-simple", [v]) => fromPortUnit (P.writeValue (P.ModeWriteSimple, v, !P.currentOutputPort))
    | ("write-simple", [v, p]) => fromPortUnit (P.writeValue (P.ModeWriteSimple, v, p))
    | ("display", [v]) => fromPortUnit (P.writeValue (P.ModeDisplay, v, !P.currentOutputPort))
    | ("display", [v, p]) => fromPortUnit (P.writeValue (P.ModeDisplay, v, p))
    | ("open-input-string", [V.Str (arr, _)]) => P.openStringInputPort (V.strToUtf8 arr)
    | ("open-output-string", []) => #1 (P.openStringOutputPort ())
    | ("open-input-bytevector", [V.Bytevec (arr, _)]) =>
        P.openBytevectorInputPort (Word8Array.vector arr, NONE)
    | ("open-output-bytevector", []) => #1 (P.openBytevectorOutputPort NONE)

    (* Conditions & R7RS errors *)
    | ("condition?", [v]) => V.Bool (R.isCondition v)
    | ("condition", xs) =>
        (case R.makeCondition xs of R.RecOk c => c | R.RecErr m => failAssert ("condition", m, xs))
    | ("simple-conditions", [v]) =>
        (case R.simpleConditions v of R.RecOk xs => V.smlToList xs | R.RecErr m => failAssert ("simple-conditions", m, args))
    | ("error-object?", [v]) => V.Bool (R.isErrorObject v)
    | ("error-object-message", [v]) =>
        (case R.errorObjectMessage v of R.RecOk s => V.makeStr (s, true) | R.RecErr m => failAssert ("error-object-message", m, args))
    | ("error-object-irritants", [v]) =>
        (case R.errorObjectIrritants v of R.RecOk l => l | R.RecErr m => failAssert ("error-object-irritants", m, args))
    | ("read-error?", [v]) => V.Bool (R.isReadError v)
    | ("file-error?", [v]) => V.Bool (R.isFileError v)
    | ("record?", [v]) => V.Bool (R.isRecord v)

    (* OS & Process *)
    | ("file-exists?", [V.Str (arr, _)]) =>
        V.Bool (OS.FileSys.access (V.strToUtf8 arr, []) handle OS.SysErr _ => false)
    | ("delete-file", [V.Str (arr, _)]) =>
        let val p = V.strToUtf8 arr in
          (OS.FileSys.remove p; V.Void)
          handle OS.SysErr (m, _) => failIo (R.rtdIo, "delete-file", m, args)
        end
    | ("command-line", []) =>
        V.smlToList (List.map (fn s => V.makeStr (s, false))
                              (CommandLine.name () :: CommandLine.arguments ()))
    | ("current-second", []) => V.Flo (Time.toReal (Time.now ()))
    | ("current-jiffy", []) => V.intInfToVal (Time.toNanoseconds (Runtime.clock ()))
    | ("jiffies-per-second", []) => V.intInfToVal (IntInf.fromInt 1000000000)
    | ("get-environment-variable", [V.Str (arr, _)]) =>
        (case OS.Process.getEnv (V.strToUtf8 arr) of
           SOME s => V.makeStr (s, false)
         | NONE => V.Bool false)
    | ("get-environment-variables", []) =>
        let
          fun splitEnv s =
            let
              val n = String.size s
              fun findEq i =
                if i >= n then (s, "")
                else if String.sub (s, i) = #"=" then
                  (String.substring (s, 0, i), String.substring (s, i + 1, n - i - 1))
                else findEq (i + 1)
              val (k, v) = findEq 0
            in
              V.cons (V.makeStr (k, false), V.makeStr (v, false))
            end
        in
          V.smlToList (List.map splitEnv (Posix.ProcEnv.environ ()))
        end
    | ("exit", []) =>
        (ignore (P.flushOutputPort (!P.currentOutputPort));
         ignore (P.flushOutputPort (!P.currentErrorPort));
         TextIO.flushOut TextIO.stdOut;
         TextIO.flushOut TextIO.stdErr;
         OS.Process.exit OS.Process.success)
    | ("exit", [v]) =>
        let
          val code =
            case v of
              V.Bool false => 1
            | V.Bool true => 0
            | V.Fix n => IntInf.toInt (IntInf.mod (IntInf.fromInt n, IntInf.fromInt 256))
            | V.Big z => IntInf.toInt (IntInf.mod (z, IntInf.fromInt 256))
            | _ => 0
        in
          ignore (P.flushOutputPort (!P.currentOutputPort));
          ignore (P.flushOutputPort (!P.currentErrorPort));
          TextIO.flushOut TextIO.stdOut;
          TextIO.flushOut TextIO.stdErr;
          if code = 0 then OS.Process.exit OS.Process.success
          else if code = 1 then OS.Process.exit OS.Process.failure
          else ((Posix.Process.exit (Word8.fromInt code)) handle _ => OS.Process.exit OS.Process.failure)
        end
    | ("emergency-exit", []) =>
        OS.Process.terminate OS.Process.success
    | ("emergency-exit", [v]) =>
        let
          val code =
            case v of
              V.Bool false => 1
            | V.Bool true => 0
            | V.Fix n => IntInf.toInt (IntInf.mod (IntInf.fromInt n, IntInf.fromInt 256))
            | V.Big z => IntInf.toInt (IntInf.mod (z, IntInf.fromInt 256))
            | _ => 0
        in
          if code = 0 then OS.Process.terminate OS.Process.success
          else if code = 1 then OS.Process.terminate OS.Process.failure
          else ((Posix.Process.exit (Word8.fromInt code)) handle _ => OS.Process.terminate OS.Process.failure)
        end

    | _ => failAssert (name, "unsupported primitive or wrong argument count/types", args)

  and callPrimCps (name : string, args : V.scm_val list, k : V.scm_val -> unit) : unit =
    case (name, args) of
      ("apply", fnVal :: argHead :: argRest) =>
        let
          fun splitLast [last] = ([], last)
            | splitLast (x :: xs) =
                let val (mid, l) = splitLast xs in (x :: mid, l) end
            | splitLast [] = ([], V.Nil)
          val (prefix, lastList) = splitLast (argHead :: argRest)
        in
          case V.listToSml lastList of
            SOME tail => C.callVal (fnVal, k, Vector.fromList (prefix @ tail))
          | NONE => C.raiseNonContinuable (R.makeAssertionError ("apply", "final argument must be proper list", [lastList]), k)
        end
    | ("$apply", fnVal :: argHead :: argRest) => callPrimCps ("apply", fnVal :: argHead :: argRest, k)
    | ("call-with-values", [V.Proc producer, V.Proc consumer]) =>
        C.callProc0 (producer, fn res =>
          C.callProcN (consumer, k, Vector.fromList (C.unpackValues res)))
    | ("dynamic-wind", [V.Proc b, V.Proc t, V.Proc a]) => C.dynamicWind (b, t, a, k)
    | ("with-exception-handler", [V.Proc h, V.Proc t]) => C.withExnHandler (h, t, k)
    | ("raise", [obj]) => C.raiseNonContinuable (obj, k)
    | ("raise-continuable", [obj]) => C.raiseContinuable (obj, k)
    | ("force", [p]) => C.forcePromiseCps (p, k)
    | ("make-parameter", [init]) => C.makeParameter (init, NONE, k)
    | ("make-parameter", [init, V.Proc conv]) => C.makeParameter (init, SOME conv, k)
    | ("hashtable-ref", [ht, key, def]) => H.hashtableRefCps (ht, key, def, k)
    | ("hashtable-set!", [ht, key, v]) => H.hashtableSetCps (ht, key, v, k)
    | ("hashtable-delete!", [ht, key]) => H.hashtableDeleteCps (ht, key, k)
    | ("hashtable-contains?", [ht, key]) => H.hashtableContainsCps (ht, key, k)
    | ("hashtable-update!", [ht, key, V.Proc p, def]) => H.hashtableUpdateCps (ht, key, p, def, k)
    | _ =>
        let
          val () = C.clearError ()
          val v = callPrimDirect (name, args)
        in
          case C.takeError () of
            SOME exn => C.raiseNonContinuable (exn, k)
          | NONE => k v
        end
end
