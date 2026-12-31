(* Shared Mid builtin types, target integer bounds, AST builder combinators,
   ABI import registry, and unit compilation pipeline reused across language
   front ends (`wam_to_mid`, `scm_to_mid`, `cl_to_mid`).

   Area: Compiler and languages *)
signature MID_BUILDER =
sig
  (* ---- Built-in Mid types and target-width integer bounds ---- *)

  (* Built-in `real` Mid type. *)
  val realTy : Ty.ty

  (* Built-in `IntInf.int` Mid type. *)
  val intinfTy : Ty.ty

  (* Built-in `Word8Array.array` Mid type. *)
  val bytesTy : Ty.ty

  (* `arrayTy t` constructs the `t array` Mid type. *)
  val arrayTy : Ty.ty -> Ty.ty

  (* `vectorTy t` constructs the `t vector` Mid type. *)
  val vectorTy : Ty.ty -> Ty.ty

  (* Minimum signed immediate fixnum for `!Target.intBits`. *)
  val fixMin : unit -> IntInf.int

  (* Maximum signed immediate fixnum for `!Target.intBits`. *)
  val fixMax : unit -> IntInf.int

  (* Minimum signed operand safe against overflow for single fixnum addition. *)
  val addSafeMin : unit -> IntInf.int

  (* Maximum signed operand safe against overflow for single fixnum addition. *)
  val addSafeMax : unit -> IntInf.int

  (* Minimum signed operand safe against overflow for fixnum multiplication. *)
  val mulSafeMin : unit -> IntInf.int

  (* Maximum signed operand safe against overflow for fixnum multiplication. *)
  val mulSafeMax : unit -> IntInf.int

  (* `fitsFixnum z` reports whether `z` fits in `[fixMin (), fixMax ()]`. *)
  val fitsFixnum : IntInf.int -> bool

  (* ---- Places ---- *)

  (* `placeAt {file, line, col}` is the place at a line and a column, both from 1, of a source, for a function's `place` or a `Mark`.

     It is `NONE` where the source is not registered (`Source.register`),
     since a place is by its offset in the text, or where `line` is 0, which
     the front ends give what no source has. *)
  val placeAt : {file : string, line : int, col : int} -> Source.span option

  (* ---- Small Mid AST builder combinators ---- *)

  (* `fresh ()` allocates a fresh Mid variable/label stamp. *)
  val fresh : unit -> int

  (* `aVar v` builds a monomorphic `Mid.Var (v, [])` atom. *)
  val aVar : int -> Mid.atom

  (* `aGlob g` builds a monomorphic `Mid.Global (g, [])` atom. *)
  val aGlob : int -> Mid.atom

  (* `cInt n` builds an `int` constant atom from host integer `n`. *)
  val cInt : int -> Mid.atom

  (* `cIntInf z` builds an `int` constant atom from `IntInf.int` `z`. *)
  val cIntInf : IntInf.int -> Mid.atom

  (* `cBool b` builds a `bool` nullary constructor atom. *)
  val cBool : bool -> Mid.atom

  (* `cStr s` builds a `string` constant atom. *)
  val cStr : string -> Mid.atom

  (* `cNil elemTy` builds an empty `elemTy list` constant atom. *)
  val cNil : Ty.ty -> Mid.atom

  (* `let1 (ty, rhs, k)` binds `rhs` of type `ty` to a fresh variable and
     passes its atom to `k`. *)
  val let1 : Ty.ty * Mid.rhs * (Mid.atom -> Mid.exp) -> Mid.exp

  (* `letU (rhs, body)` binds `rhs` of type `Ty.unit` to a fresh variable. *)
  val letU : Mid.rhs * Mid.exp -> Mid.exp

  (* `withBool (b, k)` invokes `k (cBool b)`. *)
  val withBool : bool * (Mid.atom -> Mid.exp) -> Mid.exp

  (* `prim1 (name, t1, res, a)` builds a 1-argument primitive application. *)
  val prim1 : string * Ty.ty * Ty.ty * Mid.atom -> Mid.rhs

  (* `prim2 (name, t1, t2, res, a, b)` builds a 2-argument primitive application. *)
  val prim2 : string * Ty.ty * Ty.ty * Ty.ty * Mid.atom * Mid.atom -> Mid.rhs

  (* `prim3 (name, t1, t2, t3, res, a, b, c)` builds a 3-argument primitive application. *)
  val prim3 : string * Ty.ty * Ty.ty * Ty.ty * Ty.ty * Mid.atom * Mid.atom * Mid.atom -> Mid.rhs

  (* `prim4 (name, t1, t2, t3, t4, res, a, b, c, d)` builds a 4-argument primitive application. *)
  val prim4 : string * Ty.ty * Ty.ty * Ty.ty * Ty.ty * Ty.ty * Mid.atom * Mid.atom * Mid.atom * Mid.atom -> Mid.rhs

  (* `prim5 (name, t1, t2, t3, t4, t5, res, a, b, c, d, e)` builds a 5-argument primitive application. *)
  val prim5 : string * Ty.ty * Ty.ty * Ty.ty * Ty.ty * Ty.ty * Ty.ty
              * Mid.atom * Mid.atom * Mid.atom * Mid.atom * Mid.atom -> Mid.rhs

  (* `appG (g, xs)` applies global `g` to arguments `xs`. *)
  val appG : int * Mid.atom list -> Mid.rhs

  (* `app1 (f, x)` applies atom `f` to single argument `x`. *)
  val app1 : Mid.atom * Mid.atom -> Mid.rhs

  (* `mkConN (tag, dtTy, elemTys, elems, k)` tuples `elems` and constructs `Con`. *)
  val mkConN : int * Ty.ty * Ty.ty list * Mid.atom list * (Mid.atom -> Mid.exp) -> Mid.exp

  (* `mkCons (elemTy, hd, tl, k)` constructs a list cons cell. *)
  val mkCons : Ty.ty * Mid.atom * Mid.atom * (Mid.atom -> Mid.exp) -> Mid.exp

  (* `deconN (tag, dtTy, elemTys, scrut, k)` deconstructs `scrut` and extracts
     its tuple fields into atoms passed to `k`. *)
  val deconN : int * Ty.ty * Ty.ty list * Mid.atom * (Mid.atom list -> Mid.exp) -> Mid.exp

  (* `mkFun1 (labelOpt, pTy, rTy, mkBody, k)` binds a single-argument function. *)
  val mkFun1 : string option * Ty.ty * Ty.ty * (Mid.atom -> Mid.exp) * (Mid.atom -> Mid.exp) -> Mid.exp

  (* `mkJoin (paramTys, mkBody, k)` binds a join point taking `paramTys`. *)
  val mkJoin : Ty.ty list * (Mid.atom list -> Mid.exp) * (Mid.label -> Mid.exp) -> Mid.exp

  (* `emitVector (elemTy, defaultAtom, elems, k)` constructs an immutable vector. *)
  val emitVector : Ty.ty * Mid.atom * Mid.atom list * (Mid.atom -> Mid.exp) -> Mid.exp

  (* `emitIntInf (z, k)` emits a 31-bit-safe arbitrary-precision `IntInf.int`
     expression in base-30 limbs. *)
  val emitIntInf : IntInf.int * (Mid.atom -> Mid.exp) -> Mid.exp

  (* `formatFiniteReal r` formats finite `r` with 17 significant digits using SML `~`. *)
  val formatFiniteReal : real -> string

  (* `formatFiniteRealExact r` formats finite `r` with `StringCvt.EXACT` using SML `~`. *)
  val formatFiniteRealExact : real -> string

  (* `emitRealWith fmt (r, k)` emits IEEE-754 `r` (NaN, +/-Inf, +/-0.0, finite via `fmt`). *)
  val emitRealWith : (real -> string) -> real * (Mid.atom -> Mid.exp) -> Mid.exp

  (* `emitReal (r, k)` emits IEEE-754 `r` using `formatFiniteReal`. *)
  val emitReal : real * (Mid.atom -> Mid.exp) -> Mid.exp

  (* ---- ABI import registry & unit compilation ---- *)

  (* Mutable cross-unit import registry deduplicating by `Link.key`. *)
  type import_registry

  (* `exportNumber name` computes the deterministic link export number `>= 65536` for `name`. *)
  val exportNumber : string -> int

  (* `keyStr key` encodes `Link.key` deterministically for `StringMap` indexing. *)
  val keyStr : Link.key -> string

  (* `newImportRegistry ()` creates an empty `import_registry`. *)
  val newImportRegistry : unit -> import_registry

  (* `registerImport (reg, key, paramTys, resTy, isFun)` registers or reuses an
     imported `Link.key` and returns its Mid global stamp. *)
  val registerImport : import_registry * Link.key * Ty.ty list * Ty.ty * bool -> int

  (* `importEntries reg` returns registered `(stamp, key, scheme, isFun)` tuples in order. *)
  val importEntries : import_registry -> (int * Link.key * Mid.scheme * bool) list

  (* `supportSym spec` resolves and caches a support-layer symbol import by name. *)
  val supportSym : {
    reg : import_registry,
    layer : MidSupport.layer,
    name : string,
    argTy : Ty.ty,
    resTy : Ty.ty,
    isFun : bool,
    onMissing : string -> exn
  } -> int

  (* `compileWholeMid prog` compiles a standalone whole `Mid.program` to `Code.program`. *)
  val compileWholeMid : Mid.program -> Code.program

  (* `compileMidUnitWithPasses spec` compiles a lowered `Mid.program` into a
     separately linkable `Link.unitCode`, checking export-number collisions in O(N log N). *)
  val compileMidUnitWithPasses : {
    identity : string,
    mid : Mid.program,
    passes : MidPipeline.midPass list,
    imports : (int * Link.key * Mid.scheme * bool) list,
    exports : (int * string) list,
    onError : string -> exn
  } -> Link.unitCode

  (* `compileMidUnit spec` compiles a lowered `Mid.program` using `MidPipeline.standardPasses`. *)
  val compileMidUnit : {
    identity : string,
    mid : Mid.program,
    imports : (int * Link.key * Mid.scheme * bool) list,
    exports : (int * string) list,
    onError : string -> exn
  } -> Link.unitCode
end

(* Implements: MID_BUILDER *)
structure MidBuilder :> MID_BUILDER =
struct
  structure M = Mid

  val realTy : Ty.ty = Ty.con (#stamp Types.realTycon, #name Types.realTycon, [])
  val intinfTy : Ty.ty = Ty.con (#stamp Types.intinfTycon, #name Types.intinfTycon, [])
  val bytesTy : Ty.ty = Ty.con (#stamp Types.bytearrayTycon, #name Types.bytearrayTycon, [])
  fun arrayTy (t : Ty.ty) : Ty.ty = Ty.con (#stamp Types.arrayTycon, #name Types.arrayTycon, [t])
  fun vectorTy (t : Ty.ty) : Ty.ty = Ty.con (#stamp Types.vectorTycon, #name Types.vectorTycon, [t])

  fun fixMin () : IntInf.int =
    IntInf.~ (IntInf.pow (IntInf.fromInt 2, !Target.intBits - 1))
  fun fixMax () : IntInf.int =
    IntInf.- (IntInf.pow (IntInf.fromInt 2, !Target.intBits - 1), IntInf.fromInt 1)
  fun addSafeMin () : IntInf.int =
    IntInf.~ (IntInf.pow (IntInf.fromInt 2, !Target.intBits - 2))
  fun addSafeMax () : IntInf.int =
    IntInf.- (IntInf.pow (IntInf.fromInt 2, !Target.intBits - 2), IntInf.fromInt 1)
  fun mulSafeMin () : IntInf.int =
    IntInf.~ (IntInf.pow (IntInf.fromInt 2, (!Target.intBits - 1) div 2 - 1))
  fun mulSafeMax () : IntInf.int =
    IntInf.- (IntInf.pow (IntInf.fromInt 2, (!Target.intBits - 1) div 2 - 1), IntInf.fromInt 1)

  fun fitsFixnum (z : IntInf.int) : bool =
    IntInf.>= (z, fixMin ()) andalso IntInf.<= (z, fixMax ())

  fun placeAt {file : string, line : int, col : int} : Source.span option =
    if line < 1 then NONE
    else
      Option.map (fn ({lineStarts, text, ...} : Source.file) =>
                    let val at = Vector.sub (lineStarts, Int.min (line, Vector.length lineStarts) - 1) + Int.max (col - 1, 0)
                        val at = Int.min (at, String.size text)
                    in {file = file, start = at, stop = at} end)
                 (Source.findFile file)

  fun fresh () : int = Stamp.fresh ()
  fun aVar v = M.Var (v, [])
  fun aGlob g = M.Global (g, [])
  fun cInt (n : int) = M.Const (Literal.CInt (IntInf.fromInt n), Ty.int)
  fun cIntInf (z : IntInf.int) = M.Const (Literal.CInt z, Ty.int)
  fun cBool (b : bool) = M.Con0 (if b then 1 else 0, Ty.bool)
  fun cStr (s : string) = M.Const (Literal.CString s, Ty.string)
  fun cNil (elemTy : Ty.ty) = M.Con0 (Types.nilTag (), Ty.list elemTy)

  fun let1 (ty : Ty.ty, r : M.rhs, k : M.atom -> M.exp) : M.exp =
    let val v = fresh () in M.Let (v, ([], ty), r, k (aVar v)) end

  fun letU (r : M.rhs, b : M.exp) : M.exp =
    M.Let (fresh (), ([], Ty.unit), r, b)

  fun withBool (b : bool, k : M.atom -> M.exp) : M.exp = k (cBool b)

  fun prim1 (name, t1, res, a) =
    M.Prim (name, Ty.arrow (t1, res), [a])
  fun prim2 (name, t1, t2, res, a, b) =
    M.Prim (name, Ty.arrow (Ty.tuple [t1, t2], res), [a, b])
  fun prim3 (name, t1, t2, t3, res, a, b, c) =
    M.Prim (name, Ty.arrow (Ty.tuple [t1, t2, t3], res), [a, b, c])
  fun prim4 (name, t1, t2, t3, t4, res, a, b, c, d) =
    M.Prim (name, Ty.arrow (Ty.tuple [t1, t2, t3, t4], res), [a, b, c, d])
  fun prim5 (name, t1, t2, t3, t4, t5, res, a, b, c, d, e) =
    M.Prim (name, Ty.arrow (Ty.tuple [t1, t2, t3, t4, t5], res), [a, b, c, d, e])

  fun appG (g : int, xs : M.atom list) = M.App (aGlob g, xs)
  fun app1 (f : M.atom, x : M.atom) = M.App (f, [x])

  fun mkConN (tag : int, dtTy : Ty.ty, elemTys : Ty.ty list, elems : M.atom list, k : M.atom -> M.exp) : M.exp =
    let1 (Ty.tuple elemTys, M.Tuple elems, fn tup =>
      let1 (dtTy, M.Con (tag, dtTy, tup), k))

  fun mkCons (elemTy : Ty.ty, h : M.atom, tl : M.atom, k : M.atom -> M.exp) : M.exp =
    mkConN (Types.consTag (), Ty.list elemTy, [elemTy, Ty.list elemTy], [h, tl], k)

  fun deconN (tag : int, dtTy : Ty.ty, elemTys : Ty.ty list, scrut : M.atom, k : M.atom list -> M.exp) : M.exp =
    let1 (Ty.tuple elemTys, M.Decon (tag, dtTy, scrut), fn tup =>
      let
        fun selAll (_, [], acc) = k (List.rev acc)
          | selAll (i, ty :: rest, acc) =
              let1 (ty, M.Select (i, tup), fn v => selAll (i + 1, rest, v :: acc))
      in
        selAll (0, elemTys, [])
      end)

  fun mkFun1 (labelOpt : string option, pTy : Ty.ty, rTy : Ty.ty,
              mkBody : M.atom -> M.exp, k : M.atom -> M.exp) : M.exp =
    let
      val f = fresh ()
      val p = fresh ()
      val fd : M.fundef = {
        name = f, label = labelOpt, place = NONE, tyvars = [], params = [(p, pTy)],
        result = rTy, body = mkBody (aVar p)
      }
    in
      M.Fun ([fd], k (aVar f))
    end

  fun mkJoin (paramTys : Ty.ty list, mkBody : M.atom list -> M.exp, k : M.label -> M.exp) : M.exp =
    let
      val j = fresh ()
      val ps = List.map (fn t => (fresh (), t)) paramTys
      val atoms = List.map (fn (v, _) => aVar v) ps
    in
      M.Join (j, ps, mkBody atoms, k j)
    end

  fun emitVector (elemTy : Ty.ty, defaultAtom : M.atom, elems : M.atom list, k : M.atom -> M.exp) : M.exp =
    let val n = List.length elems in
      let1 (arrayTy elemTy, prim2 ("array_new", Ty.int, elemTy, arrayTy elemTy, cInt n, defaultAtom), fn arr =>
        let
          fun fill (_, []) =
                let1 (vectorTy elemTy, prim1 ("array_to_vector", arrayTy elemTy, vectorTy elemTy, arr), k)
            | fill (i, a :: rest) =
                letU (prim3 ("array_update", arrayTy elemTy, Ty.int, elemTy, Ty.unit, arr, cInt i, a),
                      fill (i + 1, rest))
        in
          fill (0, elems)
        end)
    end

  (* 31-bit-safe base-30 limb decomposition for arbitrary-precision IntInf literals. *)
  val base30 : IntInf.int = IntInf.pow (IntInf.fromInt 2, 30)
  val smallMax : IntInf.int = IntInf.- (base30, IntInf.fromInt 1)
  val smallMin : IntInf.int = IntInf.~ base30

  fun emitIntInf (z : IntInf.int, k : M.atom -> M.exp) : M.exp =
    if IntInf.>= (z, smallMin) andalso IntInf.<= (z, smallMax) then
      let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, cIntInf z), k)
    else if IntInf.< (z, IntInf.fromInt 0) then
      emitIntInf (IntInf.~ z, fn pos =>
        let1 (intinfTy, prim1 ("intinf_neg", intinfTy, intinfTy, pos), k))
    else
      let
        val q = IntInf.quot (z, base30)
        val r = IntInf.rem (z, base30)
      in
        emitIntInf (q, fn qv =>
          let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, cIntInf base30), fn bv =>
            let1 (intinfTy, prim2 ("intinf_mul", intinfTy, intinfTy, intinfTy, qv, bv), fn prod =>
              if r = IntInf.fromInt 0 then k prod
              else
                let1 (intinfTy, prim1 ("intinf_from_int", Ty.int, intinfTy, cIntInf r), fn rv =>
                  let1 (intinfTy, prim2 ("intinf_add", intinfTy, intinfTy, intinfTy, prod, rv), k)))))
      end

  fun normalizeRealString (raw : string) : string =
    let
      val cleaned =
        String.translate (fn #"-" => "~" | #"+" => "" | c => String.str c) raw
      val hasDotOrExp =
        CharVector.exists (fn c => c = #"." orelse c = #"E" orelse c = #"e") cleaned
    in
      if hasDotOrExp then cleaned else cleaned ^ ".0"
    end

  fun formatFiniteReal (r : real) : string =
    normalizeRealString (Real.fmt (StringCvt.GEN (SOME 17)) r)

  fun formatFiniteRealExact (r : real) : string =
    normalizeRealString (Real.fmt StringCvt.EXACT r)

  fun emitRealWith (fmt : real -> string) (r : real, k : M.atom -> M.exp) : M.exp =
    if Real.isNan r then
      let1 (realTy, prim2 ("real_div", realTy, realTy, realTy,
                           M.Const (Literal.CReal "0.0", realTy),
                           M.Const (Literal.CReal "0.0", realTy)), k)
    else if not (Real.isFinite r) then
      let val num = if Real.> (r, 0.0) then "1.0" else "~1.0" in
        let1 (realTy, prim2 ("real_div", realTy, realTy, realTy,
                             M.Const (Literal.CReal num, realTy),
                             M.Const (Literal.CReal "0.0", realTy)), k)
      end
    else if Real.== (r, 0.0) then
      let val s = if Real.signBit r then "~0.0" else "0.0" in
        k (M.Const (Literal.CReal s, realTy))
      end
    else
      k (M.Const (Literal.CReal (fmt r), realTy))

  fun emitReal (r : real, k : M.atom -> M.exp) : M.exp =
    emitRealWith formatFiniteReal (r, k)

  (* a unit's own numbers are below what its exports' begin at *)
  val firstExport = 65536
  fun exportNumber (name : string) : int =
    firstExport + valOf (StringCvt.scanString (Int.scan StringCvt.HEX) (String.substring (Pickle.hash name, 0, 6)))

  fun keyStr ({unit, number} : Link.key) : string =
    unit ^ "\000" ^ Int.toString number

  type import_registry = {
    entries : (int * Link.key * M.scheme * bool) list ref,
    byKey : int StringMap.map ref,
    supportSyms : int StringMap.map ref
  }

  fun newImportRegistry () : import_registry =
    {entries = ref [], byKey = ref StringMap.empty, supportSyms = ref StringMap.empty}

  fun registerImport (reg : import_registry, key : Link.key, paramTys : Ty.ty list, resTy : Ty.ty, isFun : bool) : int =
    let val ks = keyStr key in
      case StringMap.find (!(#byKey reg), ks) of
        SOME st => st
      | NONE =>
          let
            val st = fresh ()
            val ty =
              case paramTys of
                [] => resTy
              | [t1] => Ty.arrow (t1, resTy)
              | ts => List.foldr Ty.arrow resTy ts
            val sc : M.scheme = ([], ty)
          in
            #byKey reg := StringMap.insert (!(#byKey reg), ks, st);
            #entries reg := (st, key, sc, isFun) :: !(#entries reg);
            st
          end
    end

  fun importEntries (reg : import_registry) : (int * Link.key * M.scheme * bool) list =
    List.rev (!(#entries reg))

  fun supportSym {reg : import_registry, layer : MidSupport.layer, name : string,
                  argTy : Ty.ty, resTy : Ty.ty, isFun : bool, onMissing : string -> exn} : int =
    case StringMap.find (!(#supportSyms reg), name) of
      SOME st => st
    | NONE =>
        (case MidSupport.find (layer, name) of
           SOME s =>
             let val st = registerImport (reg, #key s, [argTy], resTy, isFun) in
               #supportSyms reg := StringMap.insert (!(#supportSyms reg), name, st);
               st
             end
         | NONE => raise (onMissing ("missing support symbol: " ^ name)))

  (* what the passes know of the units before the one they are given: known
     and importedScheme for this one alone, and of the rest nothing. What
     was there is put back by the function this gives *)
  fun forUnit {whole : bool, importedScheme : int -> M.scheme option, known : unit IntMap.map} : unit -> unit =
    let
      val savedWhole = !Pass.whole
      val savedImp = !MidLint.importedScheme
      val savedKnown = !Lower.knownBefore
      val savedEffects = !Effects.imported
      val savedAcross = !Workers.across
      val savedFunctionOf = !Workers.functionOf
      val savedConstants = !Simplify.constantsBefore
    in
      Pass.whole := whole;
      MidLint.importedScheme := importedScheme;
      Lower.knownBefore := known;
      Effects.imported := StampTable.table 16;
      Workers.across := StampTable.table 16;
      Workers.functionOf := StampTable.table 16;
      Simplify.constantsBefore := StampTable.table 16;
      fn () =>
        (Pass.whole := savedWhole;
         MidLint.importedScheme := savedImp;
         Lower.knownBefore := savedKnown;
         Effects.imported := savedEffects;
         Workers.across := savedAcross;
         Workers.functionOf := savedFunctionOf;
         Simplify.constantsBefore := savedConstants)
    end

  fun compileWholeMid (midProg : M.program) : Code.program =
    let
      val restore = forUnit {whole = true, importedScheme = fn _ => NONE, known = IntMap.empty}
    in
      (let
         val mid = MidPipeline.midStage NONE (fn m => m) midProg
         val low = MidPipeline.lowOfMid MidPipeline.standardPasses mid
         val code = MidPipeline.targetStage low
       in
         restore ();
         code
       end)
      handle e => (restore (); raise e)
    end

  fun compileMidUnitWithPasses
      {identity : string,
       mid : M.program,
       passes : MidPipeline.midPass list,
       imports : (int * Link.key * M.scheme * bool) list,
       exports : (int * string) list,
       onError : string -> exn} : Link.unitCode =
    let
      val () = if identity = "" then raise (onError "unit identity must be non-empty") else ()
      val _ =
        List.foldl (fn ((_, nm), seen) =>
          let val n = exportNumber nm in
            if IntSet.member (seen, n) then
              raise (onError ("two exports of unit \"" ^ identity ^ "\" collide on link number " ^ Int.toString n))
            else IntSet.add (seen, n)
          end) IntSet.empty exports
      val impSchemes =
        List.foldl (fn ((st, _, sc, _), m) => IntMap.insert (m, st, sc)) IntMap.empty imports
      val known =
        List.foldl (fn ((st, _, _, isFun), m) => if isFun then IntMap.insert (m, st, ()) else m)
                   IntMap.empty imports
      val putBack = forUnit {whole = false, importedScheme = fn g => IntMap.find (impSchemes, g), known = known}
      fun restore () = (putBack (); Effects.clear ())
    in
      (let
         val impKeys =
           List.foldl (fn ((st, k, _, _), m) => IntMap.insert (m, st, k)) IntMap.empty imports
         val expNames =
           List.foldl (fn ((st, nm), m) => IntMap.insert (m, st, nm)) IntMap.empty exports
         val mid1 = MidPipeline.midStage NONE (fn m => m) mid
         val low = MidPipeline.lowOfMid passes mid1
         val sc = MidNative.sessionCode {identity = identity, low = low}
         val privates : int IntMap.map ref = ref IntMap.empty
         fun keyOf (s : int) : Link.key =
           if s = Link.next then Link.nextKey
           else
             case IntMap.find (impKeys, s) of
               SOME k => k
             | NONE =>
                 case IntMap.find (expNames, s) of
                   SOME nm => {unit = identity, number = exportNumber nm}
                 | NONE =>
                     {unit = identity,
                      number =
                        case IntMap.find (!privates, s) of
                          SOME n => n
                        | NONE =>
                            let val n = IntMap.size (!privates) in
                              if n < firstExport then ()
                              else raise (onError ("unit \"" ^ identity ^ "\" has more than " ^ Int.toString firstExport
                                                   ^ " names of its own"));
                              privates := IntMap.insert (!privates, s, n);
                              n
                            end}
         fun byPlace (place : 'a -> int) (l : 'a list) : 'a list =
           IntMap.values (List.foldl (fn (x, m) => IntMap.insert (m, place x, x)) IntMap.empty l)
         val u : Link.unitCode = {
           code = #code sc,
           identity = identity,
           provenance = NONE,
           globals = byPlace #2 (List.map (fn (s, ix) => (keyOf s, ix)) (#globals sc)),
           imports = byPlace #1 (List.map (fn (ix, s) => (ix, keyOf s)) (#imports sc)),
           exports = byPlace #1 (List.map (fn (s, ix) => (#number (keyOf s), ix)) (#exports sc))
         }
       in
         restore ();
         u
       end)
      handle e => (restore (); raise e)
    end

  fun compileMidUnit {identity, mid, imports, exports, onError} : Link.unitCode =
    compileMidUnitWithPasses {
      identity = identity,
      mid = mid,
      passes = MidPipeline.standardPasses,
      imports = imports,
      exports = exports,
      onError = onError
    }
end
