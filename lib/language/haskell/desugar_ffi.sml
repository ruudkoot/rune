structure HsDsForeign :> HS_DS_FOREIGN =
struct
  structure C = HsDsCore
  structure F = HsForeign
  open Core

  exception Refused of string

  val libraries : string list ref = ref []

  (* ---- types ---- *)

  (* Core's representation of a basic foreign type's values: a Word64
     that of Int64, Word64 and the pointers' addresses (D29) *)
  datatype rep = RInt | RWord64 | RDouble | RFloat | RChar | RBool

  fun builtin t =
    case stripEval t of
      TCon "Int" => SOME RInt
    | TCon "Word64" => SOME RWord64
    | TCon "Double" => SOME RDouble
    | TCon "Float" => SOME RFloat
    | TCon "Char" => SOME RChar
    | TCon "Bool" => SOME RBool
    | _ => NONE

  (* the basic foreign type of the type constructor `c`, by its Core name:
     the Prelude's by theirs, Core's Word64 (Data.Word's) by its own, a
     library's other ones by their module and name (`prefix:M.T`) *)
  fun basicOf c =
    if List.exists (fn n => n = c) F.prelude then F.preludeBasic c
    else if c = "Word64" then F.libraryBasic ("Data.Word", "Word64")
    else
      case (CharVector.findi (fn (_, ch) => ch = #":") c, List.rev (String.fields (fn ch => ch = #".") c)) of
        (SOME (i, _), name :: _ :: _) =>
          let val home = String.substring (c, i + 1, size c - i - 1 - size name - 1)
          in F.libraryBasic (home, name) end
      | _ => NONE

  fun fits (F.Integral _, RInt) = true
    | fits (F.Integral {code, ...}, RWord64) = code = 7 orelse code = 8
    | fits (F.Pointer, RWord64) = true
    | fits (F.Character, RChar) = true
    | fits (F.Boolean, RBool) = true
    | fits (F.Floating 10, RDouble) = true
    | fits (F.Floating 9, RFloat) = true
    | fits _ = false

  (* A marshallable type's view: its basic foreign type, the types from it
     down to Core's representation, each the unfolding of the newtype
     before it (the type itself first, the representation last), and the
     representation. *)
  type view = {basic : F.basic, chain : ty list, rep : rep}

  fun classify (t : ty) : view option =
    let
      fun down (t, acc) =
        case builtin t of
          SOME r => SOME (List.rev (stripEval t :: acc), r)
        | NONE => (case C.unfold (stripEval t) of SOME u => down (u, stripEval t :: acc) | NONE => NONE)
      fun go (t, acc) =
        let val t = stripEval t
        in
          case spine t of
            (TCon c, _) =>
              (case basicOf c of
                 SOME b =>
                   (case down (t, acc) of
                      SOME (chain, r) => if fits (b, r) then SOME {basic = b, chain = chain, rep = r} else NONE
                    | NONE => NONE)
               | NONE => (case C.unfold t of SOME u => go (u, t :: acc) | NONE => NONE))
          | _ => NONE
        end
    in
      go (t, [])
    end

  fun isUnit t = equalTy (stripEval t, C.unitTy)

  (* an IO type, through the newtypes at its head: the types down to `IO
     r`, which is not among them, and `r` *)
  fun ioOf t =
    case stripEval t of
      TApp (TCon "IO", r) => SOME ([], r)
    | t' => (case C.unfold t' of
               SOME u => Option.map (fn (outer, r) => (t' :: outer, r)) (ioOf u)
             | NONE => NONE)

  fun arrows (TFun (a, b)) = let val (xs, r) = arrows b in (a :: xs, r) end
    | arrows t = ([], t)

  fun foralls (TForall (a, k, b)) = let val (vs, t) = foralls b in ((a, k) :: vs, t) end
    | foralls t = ([], t)

  (* ---- expressions ---- *)

  fun int n = Lit (LInt (IntInf.fromInt n))
  fun str s = Lit (LStr s)
  fun prim (p, atoms) = Prim (p, [], atoms)
  fun bind (e, x, body) = Case (e, x, [AltDefault body])
  fun lam ([], e) = e
    | lam (bs, e) = Lam (bs, e)
  val world = TCon "World"
  fun ioTy r = TApp (TCon "IO", r)

  (* `e` of the chain's first type cast down to its last; of its last cast
     up to its first *)
  fun castDown (e, chain) = List.foldl (fn (t, e) => Cast (e, t)) e (List.drop (chain, 1))
  fun castUp (e, chain) = List.foldl (fn (t, e) => Cast (e, t)) e (List.drop (List.rev chain, 1))

  fun import {name, var, convention, entity, ty} =
    let
      fun refuse msg = raise Refused ("the foreign import of `" ^ var ^ "`: " ^ msg)
      fun viewOf (t, what) =
        case classify t of
          SOME v => v
        | NONE => refuse (what ^ " of the type " ^ CoreText.showTy t ^ ", which is no marshallable foreign type (8.4.2)")
      val (tvs, body) = foralls ty
      val tyBinders = List.map TyBinder tvs
      fun code (t, what) = if isUnit t then 0 else F.code (#basic (viewOf (t, what)))
      (* the metadata of a call: its ABI, its result's code, its arguments' *)
      fun meta (args, r) =
        String.implode (List.map Char.chr (F.abi convention :: code (r, "a result")
                                           :: List.map (fn t => code (t, "an argument")) args))

      (* `e` of the type `t` forced and encoded: `k` given the variable of
         its nine bytes *)
      fun encode (e, t, k : string -> exp) =
        let
          val {basic, chain, rep} = viewOf (t, "an argument")
          val c = F.code basic
          val v = C.fresh "fv"
          val b = C.fresh "fe"
          fun enc (p, a) = bind (prim (p, [int c, a]), b, k b)
          fun via (p, f) = let val x = C.fresh "fx" in bind (prim (p, [Var v]), x, f (Var x)) end
        in
          bind (castDown (e, chain), v,
                case rep of
                  RInt => enc ("ffi_enc_int", Var v)
                | RWord64 => enc ("ffi_enc_word", Var v)
                | RDouble => enc ("ffi_enc_real", Var v)
                | RFloat => via ("float_to_double", fn d => enc ("ffi_enc_real", d))
                | RChar => via ("char_ord", fn n => enc ("ffi_enc_int", n))
                | RBool =>
                    let val n = C.fresh "fx"
                    in
                      bind (Case (Atom (Var v), C.fresh "fb", [AltCon ("False", [], Atom (int 0)), AltDefault (Atom (int 1))]),
                            n, enc ("ffi_enc_int", Var n))
                    end)
        end
      (* the arguments, each a variable and its type, encoded in order and
         joined *)
      fun encodeAll (xs, k : atom -> exp) =
        let
          fun go ([], acc) = k acc
            | go ((x, t) :: rest, acc) =
                encode (Atom (Var x), t, fn e =>
                  case acc of
                    Lit (LStr "") => go (rest, Var e)
                  | _ => let val s = C.fresh "fs" in bind (prim ("str_concat", [acc, Var e]), s, go (rest, Var s)) end)
        in
          go (xs, str "")
        end
      (* a call's result, of the type `r`: the primitive that makes the
         call, and the value of its result's variable `n` *)
      fun result r =
        if isUnit r then ("ffi_call", fn _ => #1 (C.unitVal ()))
        else
          let val {chain, rep, ...} = viewOf (r, "a result")
          in
            case rep of
              RInt => ("ffi_call", fn n => castUp (Atom (Var n), chain))
            | RWord64 => ("ffi_call_word", fn n => castUp (Atom (Var n), chain))
            | RChar => ("ffi_call", fn n => castUp (prim ("char_chr", [Var n]), chain))
            | RBool => ("ffi_call", fn n => castUp (Case (Atom (Var n), C.fresh "fb",
                                                          [AltLit (LInt 0, Con ("False", [], [])), AltDefault (Con ("True", [], []))]),
                                                    chain))
            | RDouble => ("ffi_call_real", fn d => castUp (Atom (Var d), chain))
            | RFloat => ("ffi_call_real", fn d => castUp (prim ("float_from_double", [Var d]), chain))
          end
      (* the call of the prepared call `c` with the encoded arguments
         `args` at the token `w`: `k` given the token after it and its
         result's value *)
      fun call (c, args, w, r, k : string * exp -> exp) =
        let
          val (p, value) = result r
          val w2 = C.fresh "fw"
          val n = C.fresh "fr"
        in
          Case (prim (p, [c, args, w]), C.fresh "fu", [AltUTuple ([w2, n], k (w2, value n))])
        end
      (* an import's function of the arguments `args` and the result `res`,
         an action or pure: `prepare w k` gives `k` the token, the
         prepared call and the identities released after the call, in
         order *)
      fun function (args, res, prepare : string * (string * atom * atom list -> exp) -> exp) =
        let
          val xs = List.map (fn t => (C.fresh "fa", t)) args
          fun finish ([], w2, value, k : string * exp -> exp) = k (w2, value)
            | finish (i :: rest, w2, value, k) =
                let val w3 = C.fresh "fw" in bind (prim ("ffi_release", [i, Var w2]), w3, finish (rest, w3, value, k)) end
          val body =
            case ioOf res of
              SOME (outer, r) =>
                let
                  val w = C.fresh "fw"
                  val action =
                    lam ([ValBinder (w, world)],
                         encodeAll (xs, fn enc =>
                           prepare (w, fn (w1, c, released) =>
                             call (c, enc, Var w1, r, fn (w2, value) =>
                               finish (released, w2, value, fn (w3, value) =>
                                 let val y = C.fresh "fy" in Let (y, r, value, UTuple [Var w3, Var y]) end)))))
                in
                  castUp (Cast (action, ioTy r), outer @ [ioTy r])
                end
            | NONE =>
                let val w = C.fresh "fw"
                in
                  encodeAll (xs, fn enc =>
                    bind (prim ("real_world", []), w,
                          prepare (w, fn (w1, c, released) =>
                            call (c, enc, Var w1, res, fn (w2, value) =>
                              finish (released, w2, value, fn (_, value) => value)))))
                end
        in
          (List.map ValBinder xs, body)
        end
      (* a symbol's identity, looked for in the program's namespace, then in
         each library named: at the token `w`, `k` given the token after
         and the identity's variable; an IOError where none has it, raised
         at the type t of what k makes *)
      fun lookup (symbol, w, t, k : string * string -> exp) =
        let
          fun go ([], _) =
                let val x = C.fresh "fx"
                in
                  bind (prim ("exn_io_full", [int 8, str ("foreign: the symbol " ^ symbol ^ ", which neither the program nor " ^
                                                          "a library named has (8.5.1)"), str "", int ~1]),
                        x, Prim ("raise", [t], [Var x]))
                end
            | go (lib :: rest, w) =
                let val w1 = C.fresh "fw" val i = C.fresh "fi"
                in
                  Case (prim ("ffi_lookup", [str lib, str symbol, Var w]), C.fresh "fu",
                        [AltUTuple ([w1, i], Case (Atom (Var i), C.fresh "fz", [AltLit (LInt 0, go (rest, w1)), AltDefault (k (w1, i))]))])
                end
        in
          go ("" :: !libraries, w)
        end
      (* a value of the top level, of the type t, made once: an identity, or
         an address *)
      val cafName = "%ffi:" ^ name
      fun caf (t, make : string * (string * string -> exp) -> exp) =
        let val w = C.fresh "fw"
        in (cafName, t, bind (prim ("real_world", []), w, make (w, fn (_, i) => Atom (Var i)))) end
      (* an action of the token w, `(utuple World T)`: k given the token
         after it and its value's variable *)
      fun after (e, k : string * string -> exp) =
        let val w1 = C.fresh "fw" val x = C.fresh "fx"
        in Case (e, C.fresh "fu", [AltUTuple ([w1, x], k (w1, x))]) end
    in
      case entity of
        F.Static {symbol, address = true, ...} =>
          let val {basic, chain, ...} = viewOf (body, "an address")
          in
            case basic of
              F.Pointer =>
                {exp = lam (tyBinders, castUp (Atom (Var cafName), chain)),
                 values = [caf (TCon "Word64", fn (w, k) =>
                                  lookup (symbol, w, TCon "Word64", fn (w1, i) => after (prim ("ffi_address", [Var i, Var w1]), k)))]}
            | _ => refuse ("an address of the type " ^ CoreText.showTy body ^ ", where 8.5.1 has `Ptr a` or `FunPtr a`")
          end
      | F.Static {symbol, address = false, ...} =>
          let
            val (args, res) = arrows body
            val r = case ioOf res of SOME (_, r) => r | NONE => res
            val m = meta (args, r)
            fun prepared (w, k) =
              lookup (symbol, w, TCon "Int", fn (w1, i) =>
                let val c = C.fresh "fc" val w2 = C.fresh "fw"
                in Case (prim ("ffi_prepare", [Var i, str m, Var w1]), C.fresh "fu", [AltUTuple ([w2, c], k (w2, c))]) end)
            fun prepare (w, k) = let val c = C.fresh "fc" in bind (Atom (Var cafName), c, k (w, Var c, [])) end
            val (xs, b) = function (args, res, prepare)
          in
            {exp = lam (tyBinders @ xs, b), values = [caf (TCon "Int", prepared)]}
          end
      | F.Dynamic =>
          let
            val (fpTy, args, res) =
              case arrows body of
                (fp :: args, res) => (fp, args, res)
              | _ => refuse "a dynamic import of a type other than `FunPtr ft -> ft` (8.5.1)"
            val {chain = fpChain, basic, ...} = viewOf (fpTy, "a function pointer")
            val () = case basic of F.Pointer => () | _ => refuse "a dynamic import whose first argument is no `FunPtr ft` (8.5.1)"
            val r = case ioOf res of SOME (_, r) => r | NONE => res
            val m = meta (args, r)
            val fp = C.fresh "fp"
            (* the address adopted, a call prepared on it, and both released
               after the call (G07) *)
            fun prepare (w, k) =
              let val fv = C.fresh "fv"
              in
                bind (castDown (Atom (Var fp), fpChain), fv,
                      after (prim ("ffi_adopt", [Var fv, Var w]), fn (w1, a) =>
                        after (prim ("ffi_prepare", [Var a, str m, Var w1]), fn (w2, c) => k (w2, Var c, [Var c, Var a]))))
              end
            val (xs, b) = function (args, res, prepare)
          in
            {exp = lam (tyBinders @ [ValBinder (fp, fpTy)] @ xs, b), values = []}
          end
      | F.Wrapper =>
          let
            val (fty, fpTy, outer) =
              case arrows body of
                ([f], res) =>
                  (case ioOf res of
                     SOME (outer, p) => (f, p, outer)
                   | NONE => refuse "a wrapper of a type other than `ft -> IO (FunPtr ft)` (8.5.1)")
              | _ => refuse "a wrapper of a type other than `ft -> IO (FunPtr ft)` (8.5.1)"
            val {chain = fpChain, basic, ...} = viewOf (fpTy, "a wrapper's result")
            val () = case basic of F.Pointer => () | _ => refuse "a wrapper whose result is no `IO (FunPtr ft)` (8.5.1)"
            val (args, res) = arrows fty
            val (io, r) = case ioOf res of SOME (out, r) => (SOME out, r) | NONE => (NONE, res)
            val m = meta (args, r)
            val dflt = String.implode (List.map Char.chr (code (r, "a result") :: List.tabulate (8, fn _ => 0)))
            val f = C.fresh "ff"
            val s = C.fresh "fs"
            val w5 = C.fresh "fw"
            val xs = List.map (fn t => (C.fresh "fa", t)) args
            (* an argument's value at its offset of the encoded arguments,
               at the token w: k given the token after it and the value. A
               pointer's is an identity that lives while the callback runs,
               its address taken at once (D29); the others are read when
               they are forced *)
            fun decode (i, t, w, k : string * exp -> exp) =
              let
                val {chain, rep, basic} = viewOf (t, "an argument")
                val off = int (9 * i + 1)
                val n = C.fresh "fn"
              in
                case (basic, rep) of
                  (F.Pointer, _) =>
                    bind (prim ("ffi_dec_int", [Var s, off]), n,
                          after (prim ("ffi_address", [Var n, Var w]), fn (w1, a) => k (w1, castUp (Atom (Var a), chain))))
                | (_, RInt) => k (w, castUp (prim ("ffi_dec_int", [Var s, off]), chain))
                | (_, RWord64) => k (w, castUp (prim ("ffi_dec_word", [Var s, off]), chain))
                | (_, RChar) => k (w, bind (prim ("ffi_dec_int", [Var s, off]), n, castUp (prim ("char_chr", [Var n]), chain)))
                | (_, RBool) =>
                    k (w, castUp (Case (prim ("ffi_dec_int", [Var s, off]), n,
                                        [AltLit (LInt 0, Con ("False", [], [])), AltDefault (Con ("True", [], []))]),
                                  chain))
                | (_, RDouble) => k (w, castUp (prim ("ffi_dec_real", [Var s, off]), chain))
                | (_, RFloat) => k (w, bind (prim ("ffi_dec_real", [Var s, off]), n, castUp (prim ("float_from_double", [Var n]), chain)))
              end
            val applied = case xs of [] => Atom (Var f) | _ => App (Atom (Var f), List.map (fn (x, _) => ValArg (Var x)) xs)
            (* the result, encoded at the token w; a pointer's address given C
               as an identity adopted, which Rune holds until the next
               callback's pointer result *)
            fun encodeResult (y, w) =
              if isUnit r then let val e = C.fresh "fe" in bind (prim ("ffi_enc_int", [int 0, int 0]), e, UTuple [Var w, Var e]) end
              else
                case viewOf (r, "a result") of
                  {basic = F.Pointer, chain, ...} =>
                    let val v = C.fresh "fv" val e = C.fresh "fe"
                    in
                      bind (castDown (y, chain), v,
                            after (prim ("ffi_adopt_result", [Var v, Var w]), fn (w1, id) =>
                              bind (prim ("ffi_enc_int", [int 11, Var id]), e, UTuple [Var w1, Var e])))
                    end
                | _ => encode (y, r, fn e => UTuple [Var w, Var e])
            fun run w =
              case io of
                SOME outer =>
                  let val w6 = C.fresh "fw" val y = C.fresh "fy"
                  in
                    Case (App (Cast (castDown (applied, outer @ [ioTy r]), TFun (world, TUTuple [world, r])),
                               [ValArg (Var w)]),
                          C.fresh "fu", [AltUTuple ([w6, y], encodeResult (Atom (Var y), w6))])
                  end
              | NONE => encodeResult (applied, w)
            val decoded =
              let
                fun go ([], w) = run w
                  | go (((x, t), i) :: rest, w) = decode (i, t, w, fn (w1, e) => Let (x, t, e, go (rest, w1)))
              in
                go (ListPair.zipEq (xs, List.tabulate (length xs, fn i => i)), w5)
              end
            val h = Lam ([ValBinder (s, TEval (TCon "Str")), ValBinder (w5, world)], decoded)
            val hv = C.fresh "fh"
            val w = C.fresh "fw"
            val w2 = C.fresh "fw"
            val i = C.fresh "fi"
            val y = C.fresh "fy"
            val action =
              Lam ([ValBinder (w, world)],
                   bind (h, hv,
                         Case (prim ("ffi_wrap", [str m, str dflt, Var hv, Var w]), C.fresh "fu",
                               [AltUTuple ([w2, i], Let (y, fpTy, castUp (Atom (Var i), fpChain), UTuple [Var w2, Var y]))])))
          in
            {exp = lam (tyBinders @ [ValBinder (f, fty)], castUp (Cast (action, ioTy fpTy), outer @ [ioTy fpTy])), values = []}
          end
    end
end
