(* Common Lisp Lisp-2 symbol descriptors and polymorphic cell registries.

   Implements: CL_SYM *)
structure ClSym :> CL_SYM =
struct
  val flagConstant : word = 0w1
  val flagSpecial : word = 0w2
  val flagKeyword : word = 0w4
  val flagSpecialOp : word = 0w8
  val flagMacro : word = 0w16

  val clPkgId : int = 0
  val clUserPkgId : int = 1
  val keywordPkgId : int = 2

  type sym = {
    id : int,
    name : string,
    homePkg : int option ref,
    flags : word ref
  }

  type 'v cell = {
    sym : sym,
    valCell : 'v ref,
    valBound : bool ref,
    funCell : 'v ref,
    funBound : bool ref,
    funCleared : bool ref,
    setfFunCell : 'v ref,
    setfBound : bool ref,
    plist : (sym * 'v) list ref,
    plistCell : 'v ref
  }

  type 'v registry = {
    unbound : 'v,
    nilVal : 'v,
    tVal : 'v,
    wrapSym : sym -> 'v,
    cells : 'v cell option DynArray.t,
    lazyFunCheck : (sym -> bool) ref,
    lazyFunLookup : (sym -> 'v option) ref,
    lazyBeforeUnbind : (sym -> unit) ref,
    clearedFunRefs : bool ref list ref
  }

  type gensym_state = IntInf.int ref

  datatype gensym_arg =
      GensymDefault
    | GensymPrefix of string
    | GensymCounter of IntInf.int

  exception UnboundVariable of sym
  exception UndefinedFunction of sym
  exception ConstantSymbol of sym

  val nilSym : sym = {
    id = 0,
    name = "NIL",
    homePkg = ref (SOME clPkgId),
    flags = ref flagConstant
  }

  val tSym : sym = {
    id = 1,
    name = "T",
    homePkg = ref (SOME clPkgId),
    flags = ref flagConstant
  }

  val nextSymId : int ref = ref 2

  fun allocId () : int =
    let
      val n = !nextSymId
      val () = nextSymId := n + 1
    in
      n
    end

  fun hasFlag (s : sym, bit : word) : bool =
    Word.andb (!(#flags s), bit) <> 0w0

  fun setFlag (s : sym, bit : word, on : bool) : unit =
    let
      val cur = !(#flags s)
      val next =
        if on then Word.orb (cur, bit)
        else Word.andb (cur, Word.notb bit)
    in
      #flags s := next
    end

  fun id (s : sym) : int = #id s
  fun name (s : sym) : string = #name s
  fun homePkgId (s : sym) : int option = !(#homePkg s)

  fun setHomePkgId (s : sym, pkgOpt : int option) : unit =
    let
      val () = #homePkg s := pkgOpt
      val isKw =
        case pkgOpt of
          SOME pid => pid = keywordPkgId
        | NONE => false
    in
      setFlag (s, flagKeyword, isKw)
    end

  fun isNil (s : sym) : bool = #id s = 0
  fun isT (s : sym) : bool = #id s = 1
  fun isKeyword (s : sym) : bool = hasFlag (s, flagKeyword)
  fun isConstant (s : sym) : bool = hasFlag (s, flagConstant)
  fun setConstant (s : sym, on : bool) : unit = setFlag (s, flagConstant, on)
  fun isSpecial (s : sym) : bool = hasFlag (s, flagSpecial)
  fun setSpecial (s : sym, on : bool) : unit = setFlag (s, flagSpecial, on)
  fun isSpecialOp (s : sym) : bool = hasFlag (s, flagSpecialOp)
  fun setSpecialOp (s : sym, on : bool) : unit = setFlag (s, flagSpecialOp, on)
  fun isMacro (s : sym) : bool = hasFlag (s, flagMacro)
  fun setMacro (s : sym, on : bool) : unit = setFlag (s, flagMacro, on)

  fun isSelfEvaluating (s : sym) : bool =
    isNil s orelse isT s orelse isKeyword s

  fun equal (a : sym, b : sym) : bool = #id a = #id b
  fun compare (a : sym, b : sym) : order = Int.compare (#id a, #id b)
  fun hash (s : sym) : word = Word.fromInt (#id s)

  fun makeSymbol (sname : string) : sym = {
    id = allocId (),
    name = sname,
    homePkg = ref NONE,
    flags = ref 0w0
  }

  fun makeInterned (sname : string, pkgId : int) : sym =
    let
      val isKw = pkgId = keywordPkgId
      val initFlags =
        if isKw then Word.orb (flagKeyword, flagConstant)
        else 0w0
    in
      {
        id = allocId (),
        name = sname,
        homePkg = ref (SOME pkgId),
        flags = ref initFlags
      }
    end

  fun copySymbol (s : sym, _ : bool) : sym =
    makeSymbol (#name s)

  fun newGensymState () : gensym_state = ref (IntInf.fromInt 0)

  fun gensymCounter (st : gensym_state) : IntInf.int = !st

  fun setGensymCounter (st : gensym_state, n : IntInf.int) : unit =
    if IntInf.< (n, IntInf.fromInt 0) then raise Domain
    else st := n

  fun gensym (st : gensym_state, arg : gensym_arg) : sym =
    let
      val (prefix, n) =
        case arg of
          GensymDefault =>
            let
              val cur = !st
              val () = st := IntInf.+ (cur, IntInf.fromInt 1)
            in
              ("G", cur)
            end
        | GensymPrefix p =>
            let
              val cur = !st
              val () = st := IntInf.+ (cur, IntInf.fromInt 1)
            in
              (p, cur)
            end
        | GensymCounter k =>
            if IntInf.< (k, IntInf.fromInt 0) then raise Domain
            else ("G", k)
    in
      makeSymbol (prefix ^ IntInf.toString n)
    end

  fun newRegistry {unbound, nilVal, tVal, wrapSym} : 'v registry = {
    unbound = unbound,
    nilVal = nilVal,
    tVal = tVal,
    wrapSym = wrapSym,
    cells = DynArray.new (64, NONE),
    lazyFunCheck = ref (fn _ => false),
    lazyFunLookup = ref (fn _ => NONE),
    lazyBeforeUnbind = ref (fn _ => ()),
    clearedFunRefs = ref []
  }

  fun makeCell (reg : 'v registry, s : sym) : 'v cell =
    let
      val (initVal, initBound) =
        if isNil s then (#nilVal reg, true)
        else if isT s then (#tVal reg, true)
        else (#unbound reg, false)
    in
      {
        sym = s,
        valCell = ref initVal,
        valBound = ref initBound,
        funCell = ref (#unbound reg),
        funBound = ref false,
        funCleared = ref false,
        setfFunCell = ref (#unbound reg),
        setfBound = ref false,
        plist = ref [],
        plistCell = ref (#nilVal reg)
      }
    end

  fun peekCell (reg : 'v registry, s : sym) : 'v cell option =
    let
      val sid = #id s
      val arr = #cells reg
    in
      if sid >= 0 andalso sid < DynArray.length arr then
        DynArray.sub (arr, sid)
      else NONE
    end

  fun ensureLen (arr : 'v cell option DynArray.t, targetIdx : int) : unit =
    while DynArray.length arr <= targetIdx do
      DynArray.push (arr, NONE)

  fun cellOf (reg : 'v registry, s : sym) : 'v cell =
    let
      val sid = #id s
      val arr = #cells reg
      val () = ensureLen (arr, sid)
    in
      case DynArray.sub (arr, sid) of
        SOME c => c
      | NONE =>
          let
            val c = makeCell (reg, s)
            val () = DynArray.update (arr, sid, SOME c)
            val () =
              if isKeyword s then
                let
                  val selfVal =
                    #wrapSym reg s
                    handle ex => (DynArray.update (arr, sid, NONE); raise ex)
                in
                  #valCell c := selfVal;
                  #valBound c := true
                end
              else ()
          in
            c
          end
    end

  fun cellSym (c : 'v cell) : sym = #sym c
  fun cellValRef (c : 'v cell) : 'v ref = #valCell c
  fun cellBoundRef (c : 'v cell) : bool ref = #valBound c
  fun cellPlistRef (c : 'v cell) : 'v ref = #plistCell c

  fun boundp (reg : 'v registry, s : sym) : bool =
    !(#valBound (cellOf (reg, s)))

  fun symbolValue (reg : 'v registry, s : sym) : 'v =
    let
      val c = cellOf (reg, s)
    in
      if !(#valBound c) then !(#valCell c)
      else raise UnboundVariable s
    end

  fun setSymbolValue (reg : 'v registry, s : sym, v : 'v) : unit =
    if isConstant s orelse isSelfEvaluating s then
      raise ConstantSymbol s
    else
      let
        val c = cellOf (reg, s)
      in
        #valCell c := v;
        #valBound c := true
      end

  fun setSymbolValueInit (reg : 'v registry, s : sym, v : 'v) : unit =
    let
      val c = cellOf (reg, s)
    in
      #valCell c := v;
      #valBound c := true
    end

  fun makunbound (reg : 'v registry, s : sym) : sym =
    if isConstant s orelse isSelfEvaluating s then
      raise ConstantSymbol s
    else
      let
        val c = cellOf (reg, s)
      in
        #valCell c := #unbound reg;
        #valBound c := false;
        s
      end

  fun fboundp (reg : 'v registry, s : sym) : bool =
    case peekCell (reg, s) of
      SOME c =>
        if !(#funBound c) then true
        else if !(#funCleared c) then false
        else !(#lazyFunCheck reg) s
    | NONE => !(#lazyFunCheck reg) s

  fun symbolFunction (reg : 'v registry, s : sym) : 'v =
    case peekCell (reg, s) of
      SOME c =>
        if !(#funBound c) then !(#funCell c)
        else if !(#funCleared c) then raise UndefinedFunction s
        else
          (case !(#lazyFunLookup reg) s of
             SOME f => (
               #funCell c := f;
               #funBound c := true;
               #funCleared c := false;
               f
             )
           | NONE => raise UndefinedFunction s)
    | NONE =>
        (case !(#lazyFunLookup reg) s of
           SOME f =>
             let
               val c = cellOf (reg, s)
             in
               if !(#funBound c) then !(#funCell c)
               else (
                 #funCell c := f;
                 #funBound c := true;
                 #funCleared c := false;
                 f
               )
             end
         | NONE => raise UndefinedFunction s)

  fun setSymbolFunction (reg : 'v registry, s : sym, f : 'v) : unit =
    let
      val c = cellOf (reg, s)
    in
      #funCell c := f;
      #funBound c := true;
      #funCleared c := false
    end

  fun fmakunbound (reg : 'v registry, s : sym) : sym =
    let
      val () =
        case peekCell (reg, s) of
          SOME c =>
            if !(#funBound c) orelse !(#funCleared c) then ()
            else !(#lazyBeforeUnbind reg) s
        | NONE => !(#lazyBeforeUnbind reg) s
      val c = cellOf (reg, s)
    in
      #funCell c := #unbound reg;
      #funBound c := false;
      if not (!(#funCleared c)) then (
        #funCleared c := true;
        #clearedFunRefs reg := #funCleared c :: !(#clearedFunRefs reg)
      ) else ();
      s
    end

  fun setfBoundp (reg : 'v registry, s : sym) : bool =
    !(#setfBound (cellOf (reg, s)))

  fun symbolSetfFunction (reg : 'v registry, s : sym) : 'v =
    let
      val c = cellOf (reg, s)
    in
      if !(#setfBound c) then !(#setfFunCell c)
      else raise UndefinedFunction s
    end

  fun setSymbolSetfFunction (reg : 'v registry, s : sym, f : 'v) : unit =
    let
      val c = cellOf (reg, s)
    in
      #setfFunCell c := f;
      #setfBound c := true
    end

  fun fmakunboundSetf (reg : 'v registry, s : sym) : sym =
    let
      val c = cellOf (reg, s)
    in
      #setfFunCell c := #unbound reg;
      #setfBound c := false;
      s
    end

  fun symbolPlist (reg : 'v registry, s : sym) : (sym * 'v) list =
    !(#plist (cellOf (reg, s)))

  fun setSymbolPlist (reg : 'v registry, s : sym, entries : (sym * 'v) list) : unit =
    #plist (cellOf (reg, s)) := entries

  fun getProp (reg : 'v registry, s : sym, ind : sym) : 'v option =
    let
      fun find [] = NONE
        | find ((k, v) :: rest) =
            if equal (k, ind) then SOME v else find rest
    in
      find (!(#plist (cellOf (reg, s))))
    end

  fun putProp (reg : 'v registry, s : sym, ind : sym, v : 'v) : 'v =
    let
      val c = cellOf (reg, s)
      fun replace [] = [(ind, v)]
        | replace ((k, old) :: rest) =
            if equal (k, ind) then (k, v) :: rest
            else (k, old) :: replace rest
      val () = #plist c := replace (!(#plist c))
    in
      v
    end

  fun remProp (reg : 'v registry, s : sym, ind : sym) : bool =
    let
      val c = cellOf (reg, s)
      fun remove [] = (false, [])
        | remove ((k, v) :: rest) =
            if equal (k, ind) then (true, rest)
            else
              let
                val (hit, rest') = remove rest
              in
                (hit, (k, v) :: rest')
              end
      val (hit, next) = remove (!(#plist c))
      val () = if hit then #plist c := next else ()
    in
      hit
    end

  fun copySymbolCell (reg : 'v registry, s : sym, copyProps : bool) : sym =
    let
      val fresh = makeSymbol (#name s)
    in
      if not copyProps then fresh
      else
        let
          val src = cellOf (reg, s)
          val dst = cellOf (reg, fresh)
          val () =
            if !(#valBound src) then (
              #valCell dst := !(#valCell src);
              #valBound dst := true
            ) else ()
          val () =
            if !(#funBound src) then (
              #funCell dst := !(#funCell src);
              #funBound dst := true
            ) else if not (!(#funCleared src)) then
              (case !(#lazyFunLookup reg) s of
                 SOME f => (
                   #funCell src := f;
                   #funBound src := true;
                   #funCell dst := f;
                   #funBound dst := true
                 )
               | NONE => ())
            else ()
          val () =
            if !(#setfBound src) then (
              #setfFunCell dst := !(#setfFunCell src);
              #setfBound dst := true
            ) else ()
          val () = #plist dst := !(#plist src)
          val () = #plistCell dst := !(#plistCell src)
        in
          fresh
        end
    end

  fun setLazyFunHooks (reg : 'v registry, {check, lookup, beforeUnbind}) : unit =
    ( #lazyFunCheck reg := check;
      #lazyFunLookup reg := lookup;
      #lazyBeforeUnbind reg := beforeUnbind )

  fun resetLazyFuns (reg : 'v registry) : unit =
    ( List.app (fn r => r := false) (!(#clearedFunRefs reg));
      #clearedFunRefs reg := [] )
end
