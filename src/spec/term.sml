(* term.sml -- the book's semantic objects and phrases as first-order terms
   (runespec, docs/plans/specification.md D2).  Integers are IntInf: the
   book's integers under reading int.width are 63 bits wide, which no host's
   int is promised to hold (docs/building.md, portability rule 3); labels,
   positions and arities ride in the same constructor. *)
structure Term =
struct
  datatype term =
      Con of string * term list        (* constructor / phrase / application (head "@f") *)
    | Var of mvar ref                  (* unification variable (a metavariable of a rule) *)
    | Atom of string * int             (* a generated name: ("t", 7) TyName, ("en", 3), ("a", 2) *)
    | Str of string                    (* identifiers, labels, tyvar names *)
    | Int of IntInf.int
    | Map of (term * term) list        (* finite map, sorted by key *)
  and mvar =
      Free of {id : int, name : string, sorts : string list, ovl : string list option, eq : bool}
    | Bound of term

  val counter = ref 0
  fun fresh () = (counter := !counter + 1; !counter)

  fun newVar (name, sorts) = Var (ref (Free {id = fresh (), name = name, sorts = sorts, ovl = NONE, eq = false}))
  fun newEqVar (name, sorts) = Var (ref (Free {id = fresh (), name = name, sorts = sorts, ovl = NONE, eq = true}))
  fun newOvlVar (name, cls) = Var (ref (Free {id = fresh (), name = name, sorts = ["Type"], ovl = SOME cls, eq = false}))
  fun anyVar () = newVar ("_", [])

  (* Positions: a phrase term may be wrapped as Con ("@pos", [Int offset, phrase]), the start offset of
     the phrase in the program's source (fromast.sml).  `deref` looks through the wrapper, so every
     pattern match on a phrase ignores it; `derefRaw` keeps it, so a variable bound to a phrase keeps
     its position (unify.sml binds raw terms) and the engine can report where a rule failed. *)
  fun derefRaw t =
    case t of
      Var (ref (Bound t')) => derefRaw t'
    | _ => t
  fun deref t =
    case t of
      Var (ref (Bound t')) => deref t'
    | Con ("@pos", [_, t']) => deref t'
    | _ => t
  fun posOf t = case derefRaw t of Con ("@pos", [Int p, _]) => SOME (IntInf.toInt p) | _ => NONE
  fun withPos (p : int, t) = Con ("@pos", [Int (IntInf.fromInt p), t])

  (* ---- the integers of the book under reading int.width (63 bits), as IntInf without literals ---- *)
  val zero = IntInf.fromInt 0
  val one = IntInf.fromInt 1
  fun pow2 (n : int) : IntInf.int = if n = 0 then one else IntInf.* (IntInf.fromInt 2, pow2 (n - 1))
  val two62 = pow2 62
  val two63 = pow2 63
  val maxInt63 = IntInf.- (two62, one)          (* 2^62 - 1 *)
  val minInt63 = IntInf.~ two62                 (* ~2^62 *)
  fun ofInt (n : int) = Int (IntInf.fromInt n)
  (* upper-case hexadecimal of a non-negative integer, the same on every host *)
  fun hexString (n : IntInf.int) : string =
    let val sixteen = IntInf.fromInt 16
        fun digit d = String.sub ("0123456789ABCDEF", d)
        fun go (n, acc) = if IntInf.< (n, sixteen) then String.implode (digit (IntInf.toInt n) :: acc)
                          else go (IntInf.div (n, sixteen), digit (IntInf.toInt (IntInf.mod (n, sixteen))) :: acc)
    in if IntInf.< (n, zero) then "~" ^ go (IntInf.~ n, []) else go (n, []) end

  fun isFree t = case deref t of Var _ => true | _ => false

  (* The dynamic phase (set by the engine): closures (match, E, VE) are compared by their match alone, since their
     environments are DAGs that contain them (rule 136 compares a matched value with E(longvid) even when longvid is a
     variable, where `is <> v` then fails; no well-typed program compares two closures otherwise). *)
  val dynamicPhase = ref false
  fun isClosure t = case t of Con ("tuple", [m, _, _]) => (case deref m of Con (c, _) => String.isPrefix "match/" c | _ => false) | _ => false

  (* total order on terms (for map keys and sets) *)
  fun compare (a, b) =
    case (deref a, deref b) of
      (Str x, Str y) => String.compare (x, y)
    | (Str _, _) => LESS | (_, Str _) => GREATER
    | (Int x, Int y) => IntInf.compare (x, y)
    | (Int _, _) => LESS | (_, Int _) => GREATER
    | (Atom (k, i), Atom (k', i')) =>
        (case String.compare (k, k') of EQUAL => Int.compare (i, i') | ord => ord)
    | (Atom _, _) => LESS | (_, Atom _) => GREATER
    | (a' as Con (f, xs), b' as Con (g, ys)) =>
        if !dynamicPhase andalso isClosure a' andalso isClosure b' then compare (List.hd xs, List.hd ys)
        else (case String.compare (f, g) of EQUAL => compareList (xs, ys) | ord => ord)
    | (Con _, _) => LESS | (_, Con _) => GREATER
    | (Map xs, Map ys) => compareList (List.map (fn (k, v) => Con ("", [k, v])) xs,
                                       List.map (fn (k, v) => Con ("", [k, v])) ys)
    | (Map _, _) => LESS | (_, Map _) => GREATER
    | (Var (ref (Free {id = i, ...})), Var (ref (Free {id = j, ...}))) => Int.compare (i, j)
    | _ => EQUAL
  and compareList ([], []) = EQUAL
    | compareList ([], _) = LESS
    | compareList (_, []) = GREATER
    | compareList (x :: xs, y :: ys) = (case compare (x, y) of EQUAL => compareList (xs, ys) | ord => ord)

  fun equal (a, b) =
    case (deref a, deref b) of
      (Map [], Con ("set", [])) => true
    | (Con ("set", []), Map []) => true
    | _ => compare (a, b) = EQUAL

  (* maps *)
  fun mapInsert (m, k, v) =
    let fun go [] = [(k, v)]
          | go ((k', v') :: rest) =
              (case compare (k, k') of
                 LESS => (k, v) :: (k', v') :: rest
               | EQUAL => (k, v) :: rest
               | GREATER => (k', v') :: go rest)
    in go m end
  fun mapFind (m, k) =
    case deref k of
      Str s =>      (* an identifier key: string equality down the list (the common lookup, E(longvid) in a large E) *)
        let fun go [] = NONE
              | go ((k', v') :: rest) = (case deref k' of Str s' => if s = s' then SOME v' else go rest | _ => go rest)
        in go m end
    | _ =>
        let fun go [] = NONE
              | go ((k', v') :: rest) = if equal (k, k') then SOME v' else go rest
        in go m end
  fun mapPlus (m1, m2) = List.foldl (fn ((k, v), m) => mapInsert (m, k, v)) m1 m2   (* m1 + m2 *)
  fun mapOf m = Map (List.foldl (fn ((k, v), acc) => mapInsert (acc, k, v)) [] m)

  (* sets as Con("set", sorted elements) *)
  fun setOf xs =
    let fun ins (x, []) = [x]
          | ins (x, y :: ys) = (case compare (x, y) of LESS => x :: y :: ys | EQUAL => y :: ys | GREATER => y :: ins (x, ys))
    in Con ("set", List.foldl ins [] xs) end
  fun setElems t = case deref t of Con ("set", xs) => xs | Map m => List.map #1 m | _ => []
  fun setMember (x, s) = List.exists (fn y => equal (x, y)) (setElems s)
  fun setUnion (a, b) = setOf (setElems a @ setElems b)
  fun setInter (a, b) = setOf (List.filter (fn x => setMember (x, b)) (setElems a))
  fun setDiff (a, b) = setOf (List.filter (fn x => not (setMember (x, b))) (setElems a))
  fun setSubset (a, b) = List.all (fn x => setMember (x, b)) (setElems a)
  val emptySet = Con ("set", [])

  val unit = Con ("unit", [])
  fun tuple xs = Con ("tuple", xs)
  val fail = Con ("FAIL", [])
  fun pack e = Con ("Pack", [e])
  fun isPack t = case deref t of Con ("Pack", _) => true | _ => false
  fun isFail t = case deref t of Con ("FAIL", _) => true | _ => false

  (* the names of generated type names (TyName attributes live here) *)
  val tynames : (int * (string * int * bool)) list ref = ref []   (* id -> (name, arity, eq) *)
  fun newTyName (name, arity, eq) =
    let val i = fresh () in tynames := (i, (name, arity, eq)) :: !tynames; Atom ("t", i) end
  fun tyNameInfo i =
    case List.find (fn (j, _) => i = j) (!tynames) of SOME (_, x) => x | NONE => ("?", 0, false)
  fun tyNameName t = case deref t of Atom ("t", i) => #1 (tyNameInfo i) | _ => "?"
  fun arityOf t = case deref t of Atom ("t", i) => #2 (tyNameInfo i) | _ => 0
  fun setEq (t, b) =
    case deref t of
      Atom ("t", i) => tynames := List.map (fn (j, (n, a, e)) => if i = j then (j, (n, a, b)) else (j, (n, a, e))) (!tynames)
    | _ => ()
  val refTyName : term option ref = ref NONE     (* the type name ref of the initial basis: admits equality whatever its argument (4.4) *)
  fun isRefTyName t = case !refTyName of SOME r => equal (r, t) | NONE => false

  (* the names of exception names (rule 130 binds vid to a fresh en; the oracle prints the vid of an uncaught packet) *)
  val exnames : (int * string) list ref = ref []
  fun nameExName (t, name) = case deref t of Atom ("en", i) => exnames := (i, name) :: !exnames | _ => ()
  fun exNameName t = case deref t of Atom ("en", i) => (case List.find (fn (j, _) => i = j) (!exnames) of SOME (_, n) => n | NONE => "en" ^ Int.toString i) | _ => "?"
  (* the exception name first registered under a vid: the initial basis's (Appendix D, and the exceptions of General that
     the primitives raise, which basis.sml finds by their vid) *)
  fun findExName (name : string) : term option =
    List.foldl (fn ((i, n), acc) => if n = name then SOME (Atom ("en", i)) else acc) NONE (!exnames)

  fun flatRow t =
    case deref t of
      Con ("row", [m, tail]) => let val kvs = (case deref m of Map kvs => kvs | _ => []) val (kvs2, tl) = flatRow tail in (mapPlus (kvs, kvs2), tl) end
    | Map kvs => (kvs, Con ("closed", []))
    | t' => ([], t')

  (* printing *)
  fun sepBy (s, xs) = String.concatWith s xs
  fun toString t = toStr (0, t)
  and toStr (d, t) =
    if d > 12 then "..." else
    case deref t of
      Str s => s
    | Int n => IntInf.toString n
    | Atom ("t", i) => let val (n, _, _) = tyNameInfo i in if i < 100 then n else n ^ "#" ^ Int.toString i end
    | Atom (k, i) => k ^ Int.toString i
    | Var (ref (Free {id, name, ovl, eq, ...})) =>
        (case ovl of SOME _ => "'ov" ^ Int.toString id | NONE => (if eq then "''" else "'") ^ Int.toString id)
    | Var _ => "?"
    | Map [] => "{}"
    | Map kvs => "{" ^ sepBy (", ", List.map (fn (k, v) => toStr (d+1, k) ^ " |-> " ^ toStr (d+1, v)) kvs) ^ "}"
    | Con ("tuple", [m, e, ve]) =>
        (* a function closure (match, E, VE): never print its environment (closures capture environments that capture closures) *)
        (case deref m of
           Con (c, _) => if String.isPrefix "match/" c then "(fn-closure, " ^ short e ^ ", " ^ short ve ^ ")"
                         else "(" ^ sepBy (", ", List.map (fn x => toStr (d+1, x)) [m, e, ve]) ^ ")"
         | _ => "(" ^ sepBy (", ", List.map (fn x => toStr (d+1, x)) [m, e, ve]) ^ ")")
    | Con ("tuple", xs) => "(" ^ sepBy (", ", List.map (fn x => toStr (d+1, x)) xs) ^ ")"
    | Con ("set", xs) => "{" ^ sepBy (", ", List.map (fn x => toStr (d+1, x)) xs) ^ "}"
    | Con ("->", [a, b]) => "(" ^ toStr (d+1, a) ^ " -> " ^ toStr (d+1, b) ^ ")"
    | Con ("con", [tys, tn]) =>
        (case deref tys of
           Con ("tys", []) => toStr (d, tn)
         | Con ("tys", [x]) => toStr (d+1, x) ^ " " ^ toStr (d, tn)
         | Con ("tys", xs) => "(" ^ sepBy (", ", List.map (fn x => toStr (d+1, x)) xs) ^ ") " ^ toStr (d, tn)
         | _ => toStr (d+1, tys) ^ " " ^ toStr (d, tn))
    | Con ("rec", [row]) =>
        let val (fs, tail) = flatRow row
            val fstrs = List.map (fn (k, v) => toStr (d+1, k) ^ ": " ^ toStr (d+1, v)) fs
            val tl = (case deref tail of Con ("closed", []) => [] | v => ["... " ^ toStr (d+1, v)])
        in if List.null tl andalso List.all (fn (k, _) => case deref k of Int _ => true | _ => false) fs andalso not (List.null fs)
           then "(" ^ sepBy (" * ", List.map (fn (_, v) => toStr (d+1, v)) fs) ^ ")"
           else "{" ^ sepBy (", ", fstrs @ tl) ^ "}" end
    | Con ("tyvar", [Str s]) => s
    | Con ("forall", [Con ("tyvars", []), tau]) => toStr (d, tau)
    | Con ("forall", [tvs, tau]) => "forall " ^ toStr (d+1, tvs) ^ ". " ^ toStr (d+1, tau)
    | Con ("tyvars", xs) => sepBy (" ", List.map (fn x => toStr (d+1, x)) xs)
    | Con ("tys", xs) => "(" ^ sepBy (", ", List.map (fn x => toStr (d+1, x)) xs) ^ ")"
    | Con ("Env", [se, te, ve]) => "Env(" ^ toStr (d+1, se) ^ "; " ^ toStr (d+1, te) ^ "; " ^ toStr (d+1, ve) ^ ")"
    | Con ("Context", [t, u, e]) => "Context(" ^ toStr (d+1, t) ^ "; " ^ toStr (d+1, u) ^ "; " ^ toStr (d+1, e) ^ ")"
    | Con ("Pack", [e]) => "[" ^ toStr (d+1, e) ^ "]"
    | Con (c, []) => c
    | Con (c, xs) => c ^ "(" ^ sepBy (", ", List.map (fn x => toStr (d+1, x)) xs) ^ ")"

  (* abbreviated printing for derivation lines: environments are summarised *)
  and short t =
    case deref t of
      Con ("Env", [se, te, ve]) => "E{" ^ Int.toString (mapSize se) ^ "," ^ Int.toString (mapSize te) ^ "," ^ Int.toString (mapSize ve) ^ "}"
    | Con ("Context", [_, u, e]) => "C" ^ (if List.null (setElems u) then "" else "{U=" ^ toString u ^ "}") ^ "/" ^ short e
    | Con ("Basis", [_, _, _, e]) => "B/" ^ short e
    | Con ("tuple", [a, b]) => (case deref a of Con ("Basis", _) => "(" ^ short a ^ ", " ^ short b ^ ")" | _ => toString t)   (* Chapter 8's (B_STAT, B_DYN) *)
    | Con ("State", [mem, ens]) => "s{" ^ Int.toString (mapSize mem) ^ "," ^ Int.toString (List.length (setElems ens)) ^ "}"
    | Con ("tuple", [m, e, ve]) =>
        (case deref m of Con (c, _) => if String.isPrefix "match/" c then "(fn-closure, " ^ short e ^ ", " ^ short ve ^ ")" else toString t | _ => toString t)
    | Map kvs => if List.length kvs > 6 then "{" ^ Int.toString (List.length kvs) ^ " entries}" else toString t
    | _ => toString t
  and mapSize t = case deref t of Map kvs => List.length kvs | _ => 0

end
