(* HsIface: a unit's interface written as bytes and read back. A number
   is a varint, seven bits a byte, the least first, a whole number
   zigzagged; a string is the number of its place in the table of strings
   the text begins with, each written once, in the order the interface
   first names it, so that the keys and names an interface repeats cost a
   number each to write and to read, and are one string each once read; a
   list is its length and its items; a choice is a byte.

   A predicate of one argument, a class of one parameter whose
   superclasses are at it, and an instance whose head has Haskell 98's
   shape are written as Haskell 98's are, so that a Haskell 98 module's
   interface keeps its bytes: another predicate's arguments, another
   class's kinds and superclasses, follow a mark, `#`, which no type and
   no kind begins with, and another instance's head and how it may overlap
   another follow the empty type constructor and the module that declares
   it. A value whose type's variables a type argument may name (the
   haskell2010 roadmap's M24) writes the number of its scheme's variables
   less one, negated, which no Haskell 98 module's value writes. *)
structure HsIface :> HS_IFACE =
struct
  structure T = HsTypes
  structure Mo = HsModules

  fun overlapCode HsClasses.Exclusive = 0
    | overlapCode HsClasses.Overlappable = 1
    | overlapCode HsClasses.Overlapping = 2
    | overlapCode HsClasses.Overlaps = 3
    | overlapCode HsClasses.Incoherent = 4
  fun overlapOf 1 = HsClasses.Overlappable
    | overlapOf 2 = HsClasses.Overlapping
    | overlapOf 3 = HsClasses.Overlaps
    | overlapOf 4 = HsClasses.Incoherent
    | overlapOf _ = HsClasses.Exclusive

  type t = {modules : HsModIface.t list, unfoldings : string list, strictness : (string * string) list}

  exception Bad of string

  val magic = "HsIface"
  val version = 4   (* 3: the strictness section (M24), after F's 2; 4: a class's defaults *)

  (* ---- writing ---- *)

  (* bytes gathered in place, in an array that doubles when it is full *)
  type buffer = {bytes : CharArray.array ref, used : int ref}
  fun buffer () : buffer = {bytes = ref (CharArray.array (256, #"\000")), used = ref 0}
  fun room ({bytes, used} : buffer, n : int) =
    if !used + n <= CharArray.length (!bytes) then ()
    else
      let val bigger = CharArray.array (Int.max (2 * CharArray.length (!bytes), !used + n), #"\000")
      in CharArray.copy {src = !bytes, dst = bigger, di = 0}; bytes := bigger end
  fun byte (b as {bytes, used} : buffer, n : int) = (room (b, 1); CharArray.update (!bytes, !used, Char.chr n); used := !used + 1)
  fun chars (b as {bytes, used} : buffer, s : string) =
    (room (b, size s); CharArray.copyVec {src = s, dst = !bytes, di = !used}; used := !used + size s)
  fun contents ({bytes, used} : buffer) = String.substring (CharArray.vector (!bytes), 0, !used)
  fun nat (b, n : int) = if n < 128 then byte (b, n) else (byte (b, 128 + n mod 128); nat (b, n div 128))

  (* a writer: the interface's bytes, and its strings by their places *)
  type w = {out : buffer, places : int HsStringMap.map ref, strings : string list ref, count : int ref}
  fun int (w : w, n : int) = nat (#out w, if n >= 0 then 2 * n else ~2 * n - 1)
  fun str (w : w, s : string) =
    case HsStringMap.find (!(#places w), s) of
      SOME i => nat (#out w, i)
    | NONE =>
        let val i = !(#count w)
        in #places w := HsStringMap.insert (!(#places w), s, i); #strings w := s :: !(#strings w); #count w := i + 1;
           nat (#out w, i)
        end
  fun tag (w : w, c : char) = byte (#out w, Char.ord c)
  fun bool (w, b) = tag (w, if b then #"t" else #"f")
  fun list f (w : w, xs) = (nat (#out w, length xs); List.app (fn x => f (w, x)) xs)
  fun option f (w, x) = case x of NONE => tag (w, #"n") | SOME v => (tag (w, #"s"); f (w, v))

  fun kind (w, k : T.kind) =
    case k of
      T.KStar => tag (w, #"*")
    | T.KFun (a, b) => (tag (w, #"F"); kind (w, a); kind (w, b))
    | T.KVar (ref (T.KLink k')) => kind (w, k')
    | T.KVar (ref (T.KFree _)) => tag (w, #"*")   (* Haskell 98 defaults an unsolved kind to * (4.6) *)
  (* a polytype (M26), `P`: its variables' names and kinds, its context and
     its type, a variable of its own `B` and its place among those bound,
     innermost first; written only where a type has one, so that no
     interface without one moves (D9) *)
  fun tyIn bound (w, t : T.ty) =
    case t of
      T.TCon c => (tag (w, #"C"); str (w, c))
    | T.TAp (a, b) => (tag (w, #"A"); tyIn bound (w, a); tyIn bound (w, b))
    | T.TGen i => (tag (w, #"G"); int (w, i))
    | T.TMeta (ref (T.Link t')) => tyIn bound (w, t')
    | T.TMeta (ref (T.Free {id, ...})) => raise Bad ("an interface's type holds the unsolved variable " ^ Int.toString id)
    | T.TRigid {id, name} =>
        (case List.find (fn (i, _) => i = id) (ListPair.zip (bound, List.tabulate (length bound, fn i => i))) of
           SOME (_, k) => (tag (w, #"B"); int (w, k))
         | NONE => (tag (w, #"R"); int (w, id); str (w, name)))
    | T.TForall (vs, ps, b) =>
        let val bound' = List.rev (List.map (fn ({id, ...}, _) => id) vs) @ bound
        in
          tag (w, #"P");
          list (fn (w, ({name, ...} : T.rigid, k)) => (str (w, name); kind (w, k))) (w, vs);
          list (predIn bound') (w, ps);
          tyIn bound' (w, b)
        end
  and predIn bound (w, {cls, tys} : T.pred) =
    (str (w, cls);
     case tys of
       [t] => tyIn bound (w, t)
     | _ => (tag (w, #"#"); list (tyIn bound) (w, tys)))
  fun ty (w, t) = tyIn [] (w, t)
  fun pred (w, p) = predIn [] (w, p)
  fun scheme (w, {vars, ctx, ty = t} : T.scheme) = (int (w, vars); list pred (w, ctx); ty (w, t))
  fun space (w, s) = tag (w, case s of Mo.Value => #"v" | Mo.Type => #"t")
  fun entity (w, {space = sp, home, name} : Mo.entity) = (space (w, sp); str (w, home); str (w, name))
  fun sort (w, s) =
    tag (w, case s of Mo.Var => #"v" | Mo.Con => #"c" | Mo.Field => #"f" | Mo.Label => #"l" | Mo.Method => #"m"
                    | Mo.TyCon => #"t" | Mo.Synonym => #"s" | Mo.Class => #"k")
  fun def (w, {entity = e, sort = s, parent, arity, span = {file, start, stop}} : Mo.def) =
    (entity (w, e); sort (w, s); option entity (w, parent); int (w, arity); str (w, file); int (w, start); int (w, stop))
  fun fixity (w, (k, (f, p))) =
    (str (w, k); tag (w, case f of HsAst.Infix => #"n" | HsAst.Infixl => #"l" | HsAst.Infixr => #"r"); int (w, p))

  fun part (w, {values, tycons, classes, instances, cons, fields, methods, specified} : HsInfer.part) =
    let val spec = List.foldl (fn (k, m) => HsStringMap.insert (m, k, ())) HsStringMap.empty specified in
    list (fn (w, (k, s as {vars, ctx, ty = t})) =>
            (str (w, k);
             if HsStringMap.member (spec, k) then (int (w, ~1 - vars); list pred (w, ctx); ty (w, t))
             else scheme (w, s)))
         (w, values);
     list (fn (w, {key, kind = k, params, synonym, cons, newtype}) =>
             (str (w, key); kind (w, k); int (w, params); option ty (w, synonym); list str (w, cons); bool (w, newtype)))
          (w, tycons);
     list (fn (w, c as {key, supers, methods, kinds, defaults, fundeps}) =>
             (str (w, key);
              (case (kinds, List.all (fn {tys, ...} => case tys of [T.TGen 0] => true | _ => false) supers, fundeps) of
                 ([k], true, []) => (list str (w, HsClasses.superNames c); list str (w, methods); kind (w, k))
               | (_, _, []) =>
                   (list str (w, []); list str (w, methods); tag (w, #"#"); list kind (w, kinds); list pred (w, supers))
               | _ =>
                   (* a class with functional dependencies (M23): its mark
                      `|`, one of none keeping its bytes *)
                   (list str (w, []); list str (w, methods); tag (w, #"|"); list kind (w, kinds); list pred (w, supers);
                    list (fn (w, (xs, ys)) => (list int (w, xs); list int (w, ys))) (w, fundeps)));
              list str (w, defaults)))
          (w, classes);
     list (fn (w, {id, cls, tycon, vars, head, ctx, derived, home, overlap}) =>
             (str (w, id); str (w, cls); str (w, tycon); int (w, vars); list pred (w, ctx); bool (w, derived); str (w, home);
              if tycon = "" then (list ty (w, head); int (w, overlapCode overlap)) else ()))
          (w, instances);
     list (fn (w, (k, {tycon, arity, fields, strict})) =>
             (str (w, k); str (w, tycon); int (w, arity); list str (w, fields); list bool (w, strict)))
          (w, cons);
     list (fn (w, (k, {tycon, ty = t, cons})) =>
             (str (w, k); str (w, tycon); ty (w, t); list (fn (w, (c, i)) => (str (w, c); int (w, i))) (w, cons)))
          (w, fields);
     list (fn (w, (k, {cls, scheme = s})) => (str (w, k); str (w, cls); scheme (w, s))) (w, methods)
    end

  fun moduleTo (w, {id, exports, defs, fixities, checked} : HsModIface.t) =
    (str (w, id); list entity (w, exports); list def (w, defs); list fixity (w, fixities); part (w, checked))

  (* the mark and the version, the table of strings, then what f writes *)
  fun written f x =
    let
      val w = {out = buffer (), places = ref HsStringMap.empty, strings = ref [], count = ref 0}
      val () = f (w, x)
      val all = buffer ()
      val () = (nat (all, size magic); chars (all, magic); nat (all, version))
      val () = (nat (all, !(#count w)); List.app (fn s => (nat (all, size s); chars (all, s))) (List.rev (!(#strings w))))
    in
      contents all ^ contents (#out w)
    end

  fun encodeModule m = written moduleTo m
  fun encode ({modules, unfoldings, strictness} : t) =
    written (fn (w, ()) => (list moduleTo (w, modules); list str (w, unfoldings);
                            list (fn (w, (f, s)) => (str (w, f); str (w, s))) (w, strictness))) ()

  (* ---- reading ---- *)

  type r = {s : string, pos : int ref, strings : string vector}
  fun bad (r : r, what) = raise Bad ("at " ^ Int.toString (!(#pos r)) ^ ": " ^ what ^ " is wanted")
  fun rbyte (r as {s, pos, ...} : r) =
    if !pos >= size s then bad (r, "a byte") else Char.ord (String.sub (s, !pos)) before pos := !pos + 1
  fun rnat r =
    let
      fun go (scale, acc, k) =
        let val b = rbyte r
        in
          if b < 128 then acc + scale * b
          else if k = 4 then bad (r, "a number in range")
          else go (scale * 128, acc + scale * (b - 128), k + 1)
        end
    in go (1, 0, 0) handle Overflow => bad (r, "a number in range") end
  fun rint r = let val n = rnat r in if n mod 2 = 0 then n div 2 else ~(n div 2) - 1 end
  fun rstr (r as {strings, ...} : r) =
    let val i = rnat r
    in if i < Vector.length strings then Vector.sub (strings, i) else bad (r, "a string of the table") end
  fun rtag r = Char.chr (rbyte r)
  (* the next byte as a tag, read where it is `c` *)
  fun rmark (r as {s, pos, ...} : r, c : char) =
    if !pos < size s andalso String.sub (s, !pos) = c then (pos := !pos + 1; true) else false
  fun rbool r = case rtag r of #"t" => true | #"f" => false | _ => bad (r, "t or f")
  fun rlist f r =
    let
      val n = rnat r
      fun go (0, acc) = List.rev acc
        | go (k, acc) = go (k - 1, f r :: acc)
    in go (n, []) end
  fun roption f r = case rtag r of #"n" => NONE | #"s" => SOME (f r) | _ => bad (r, "n or s")

  fun rkind r =
    case rtag r of
      #"*" => T.KStar
    | #"F" => let val a = rkind r in T.KFun (a, rkind r) end
    | _ => bad (r, "a kind")
  fun rtyIn bound r =
    case rtag r of
      #"C" => T.TCon (rstr r)
    | #"A" => let val a = rtyIn bound r in T.TAp (a, rtyIn bound r) end
    | #"G" => T.TGen (rint r)
    | #"R" => let val i = rint r in T.TRigid {id = i, name = rstr r} end
    | #"B" => let val i = rint r in if i < length bound then T.TRigid (List.nth (bound, i)) else bad (r, "a bound variable") end
    | #"P" =>
        let
          val vs = rlist (fn r => let val n = rstr r in (T.newBound n, rkind r) end) r
          val bound' = List.rev (List.map #1 vs) @ bound
          val ps = rlist (rpredIn bound') r
        in
          T.TForall (vs, ps, rtyIn bound' r)
        end
    | _ => bad (r, "a type")
  and rpredIn bound r =
    let val c = rstr r in {cls = c, tys = if rmark (r, #"#") then rlist (rtyIn bound) r else [rtyIn bound r]} end
  fun rty r = rtyIn [] r
  fun rpred r = rpredIn [] r
  fun rscheme r = let val v = rint r val c = rlist rpred r in {vars = v, ctx = c, ty = rty r} end
  fun rspace r = case rtag r of #"v" => Mo.Value | #"t" => Mo.Type | _ => bad (r, "v or t")
  fun rentity r = let val sp = rspace r val h = rstr r in {space = sp, home = h, name = rstr r} end
  fun rsort r =
    case rtag r of
      #"v" => Mo.Var | #"c" => Mo.Con | #"f" => Mo.Field | #"l" => Mo.Label | #"m" => Mo.Method | #"t" => Mo.TyCon
    | #"s" => Mo.Synonym | #"k" => Mo.Class | _ => bad (r, "a sort")
  fun rdef r =
    let
      val e = rentity r val s = rsort r val p = roption rentity r val a = rint r
      val file = rstr r val start = rint r val stop = rint r
    in {entity = e, sort = s, parent = p, arity = a, span = {file = file, start = start, stop = stop}} end
  fun rfixity r =
    let
      val k = rstr r
      val f = case rtag r of #"n" => HsAst.Infix | #"l" => HsAst.Infixl | #"r" => HsAst.Infixr | _ => bad (r, "a fixity")
    in (k, (f, rint r)) end
  fun rpart r : HsInfer.part =
    let
      val marked = ref []
      val values = rlist (fn r => let
                                    val k = rstr r
                                    val v = rint r
                                    val c = rlist rpred r
                                  in
                                    if v < 0 then marked := k :: !marked else ();
                                    (k, {vars = if v < 0 then ~1 - v else v, ctx = c, ty = rty r})
                                  end) r
      val tycons = rlist (fn r => let val key = rstr r val k = rkind r val params = rint r val syn = roption rty r
                                      val cons = rlist rstr r
                                  in {key = key, kind = k, params = params, synonym = syn, cons = cons, newtype = rbool r} end) r
      val classes = rlist (fn r => let val key = rstr r val names = rlist rstr r val methods = rlist rstr r
                                       val (kinds, supers, fundeps) =
                                         if rmark (r, #"#") then let val ks = rlist rkind r in (ks, rlist rpred r, []) end
                                         else if rmark (r, #"|") then
                                           let
                                             val ks = rlist rkind r
                                             val sps = rlist rpred r
                                           in
                                             (ks, sps, rlist (fn r => let val xs = rlist rint r in (xs, rlist rint r) end) r)
                                           end
                                         else ([rkind r], List.map (fn s => {cls = s, tys = [T.TGen 0]}) names, [])
                                   in {key = key, supers = supers, methods = methods, kinds = kinds, defaults = rlist rstr r,
                                       fundeps = fundeps} end) r
      val instances = rlist (fn r => let val id = rstr r val cls = rstr r val tycon = rstr r val vars = rint r
                                         val ctx = rlist rpred r val derived = rbool r val home = rstr r
                                         val (head, overlap) =
                                           if tycon = "" then let val h = rlist rty r in (h, overlapOf (rint r)) end
                                           else (HsClasses.simpleHead (tycon, vars), HsClasses.Exclusive)
                                     in {id = id, cls = cls, tycon = tycon, vars = vars, head = head, ctx = ctx, derived = derived,
                                         home = home, overlap = overlap} end) r
      val cons = rlist (fn r => let val k = rstr r val tycon = rstr r val arity = rint r val fields = rlist rstr r
                                in (k, {tycon = tycon, arity = arity, fields = fields, strict = rlist rbool r}) end) r
      val fields = rlist (fn r => let val k = rstr r val tycon = rstr r val t = rty r
                                  in (k, {tycon = tycon, ty = t, cons = rlist (fn r => let val c = rstr r in (c, rint r) end) r})
                                  end) r
      val methods = rlist (fn r => let val k = rstr r val cls = rstr r in (k, {cls = cls, scheme = rscheme r}) end) r
    in
      {values = values, tycons = tycons, classes = classes, instances = instances, cons = cons, fields = fields,
       methods = methods, specified = List.rev (!marked)}
    end
  fun rmodule r : HsModIface.t =
    let
      val id = rstr r val exports = rlist rentity r val defs = rlist rdef r val fixities = rlist rfixity r
    in {id = id, exports = exports, defs = defs, fixities = fixities, checked = rpart r} end

  (* the mark, the version and the table of strings, then what f reads,
     to the end *)
  fun reading f s =
    let
      val r0 = {s = s, pos = ref 0, strings = Vector.fromList []}
      fun rchars n =
        let val p = !(#pos r0)
        in if n < 0 orelse p + n > size s then bad (r0, "a string") else String.substring (s, p, n) before #pos r0 := p + n end
      val () = if rchars (rnat r0) = magic then () else bad (r0, "HsIface's mark")
      val () = if rnat r0 = version then () else bad (r0, "HsIface's version " ^ Int.toString version)
      val strings = Vector.fromList (List.tabulate (rnat r0, fn _ => rchars (rnat r0)))
      val r = {s = s, pos = #pos r0, strings = strings}
      val x = f r
    in if !(#pos r) = size s then x else bad (r, "the end") end

  fun decodeModule s = reading rmodule s
  fun decode s =
    reading (fn r =>
               let
                 val modules = rlist rmodule r
                 val unfoldings = rlist rstr r
               in {modules = modules, unfoldings = unfoldings,
                   strictness = rlist (fn r => let val f = rstr r in (f, rstr r) end) r} end)
            s
end
