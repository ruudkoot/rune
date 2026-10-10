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
    | Map of tmap                      (* finite map: a balanced tree ordered by compare (the gate's remedy (c)); its in-order
                                          list, mapList, is the printed form and the order every output had when the map was a sorted list *)
  and mvar =
      Free of {id : int, name : string, sorts : int, ovl : string list option, eq : bool}
    | Bound of term
  and tmap = ME | MT of int * tmap * term * term * tmap * int ref     (* height, left, key, value, right; the identity slot of the
                                                                  image writer (image.sml): 0 until the node is written, then its number *)

  (* The sorts of a variable (the metavariable classes it may stand for) are interned: `sorts` is the id of a sort set in
     SpecUnify's table, where the checker of the set is built once at load (the gate's remedy (b): no sort string is
     looked up at a binding).  Id 0 is the empty set, every term; sortOfType is the id of ["Type"], set by SpecUnify. *)
  val sortNone = 0
  val sortOfType = ref 0

  val counter = ref 0
  fun fresh () = (counter := !counter + 1; !counter)

  fun newVar (name, sorts : int) = Var (ref (Free {id = fresh (), name = name, sorts = sorts, ovl = NONE, eq = false}))
  fun newEqVar (name, sorts : int) = Var (ref (Free {id = fresh (), name = name, sorts = sorts, ovl = NONE, eq = true}))
  fun newOvlVar (name, cls) = Var (ref (Free {id = fresh (), name = name, sorts = !sortOfType, ovl = SOME cls, eq = false}))
  fun anyVar () = newVar ("_", sortNone)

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

  (* the entries of a map in key order (the maps' operations are below, after compare) *)
  fun mapFoldl f acc m = (case m of ME => acc | MT (_, l, k, v, r, _) => mapFoldl f (f ((k, v), mapFoldl f acc l)) r)     (* in order *)
  fun mapFoldr f acc m = (case m of ME => acc | MT (_, l, k, v, r, _) => mapFoldr f (f ((k, v), mapFoldr f acc r)) l)
  fun mapList m = mapFoldr (fn (kv, acc) => kv :: acc) [] m                     (* the entries in key order *)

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
    | (Map xs, Map ys) => compareList (List.map (fn (k, v) => Con ("", [k, v])) (mapList xs),
                                       List.map (fn (k, v) => Con ("", [k, v])) (mapList ys))
    | (Map _, _) => LESS | (_, Map _) => GREATER
    | (Var (ref (Free {id = i, ...})), Var (ref (Free {id = j, ...}))) => Int.compare (i, j)
    | _ => EQUAL
  and compareList ([], []) = EQUAL
    | compareList ([], _) = LESS
    | compareList (_, []) = GREATER
    | compareList (x :: xs, y :: ys) = (case compare (x, y) of EQUAL => compareList (xs, ys) | ord => ord)

  fun equal (a, b) =
    case (deref a, deref b) of
      (Map ME, Con ("set", [])) => true
    | (Con ("set", []), Map ME) => true
    | _ => compare (a, b) = EQUAL

  (* ---- maps: AVL trees ordered by compare; an insertion replaces the entry of an equal key, as the sorted list did ---- *)
  val mapEmpty = ME
  fun mapIsEmpty ME = true | mapIsEmpty _ = false
  fun mapHeight ME = 0 | mapHeight (MT (h, _, _, _, _, _)) = h
  fun mapNode (l, k, v, r) = MT (Int.max (mapHeight l, mapHeight r) + 1, l, k, v, r, ref 0)
  fun rotL (MT (_, l, k, v, MT (_, rl, rk, rv, rr, _), _)) = mapNode (mapNode (l, k, v, rl), rk, rv, rr)
    | rotL t = t
  fun rotR (MT (_, MT (_, ll, lk, lv, lr, _), k, v, r, _)) = mapNode (ll, lk, lv, mapNode (lr, k, v, r))
    | rotR t = t
  fun mapBalance (l, k, v, r) =
    let val hl = mapHeight l val hr = mapHeight r
    in if hl > hr + 1 then
         (case l of
            MT (_, ll, _, _, lr, _) => if mapHeight ll >= mapHeight lr then rotR (mapNode (l, k, v, r)) else rotR (mapNode (rotL l, k, v, r))
          | ME => mapNode (l, k, v, r))
       else if hr > hl + 1 then
         (case r of
            MT (_, rl, _, _, rr, _) => if mapHeight rr >= mapHeight rl then rotL (mapNode (l, k, v, r)) else rotL (mapNode (l, k, v, rotR r))
          | ME => mapNode (l, k, v, r))
       else mapNode (l, k, v, r)
    end
  fun mapInsert (m, k, v) =
    case m of
      ME => MT (1, ME, k, v, ME, ref 0)
    | MT (h, l, k', v', r, _) =>
        (case compare (k, k') of
           LESS => mapBalance (mapInsert (l, k, v), k', v', r)
         | EQUAL => MT (h, l, k, v, r, ref 0)
         | GREATER => mapBalance (l, k', v', mapInsert (r, k, v)))
  fun mapFind (m, k) =
    case m of
      ME => NONE
    | MT (_, l, k', v, r, _) => (case compare (k, k') of LESS => mapFind (l, k) | EQUAL => SOME v | GREATER => mapFind (r, k))
  fun mapOfList kvs = List.foldl (fn ((k, v), m) => mapInsert (m, k, v)) ME kvs
  fun mapPlus (m1, m2) = mapFoldl (fn ((k, v), m) => mapInsert (m, k, v)) m1 m2   (* m1 + m2 *)
  fun mapOf kvs = Map (mapOfList kvs)
  fun mapCount m = mapFoldl (fn (_, n) => n + 1) 0 m
  fun mapMapv f m = (case m of ME => ME | MT (h, l, k, v, r, _) => MT (h, mapMapv f l, k, f (k, v), mapMapv f r, ref 0))   (* the values, in key order *)
  fun mapAll p m = (case m of ME => true | MT (_, l, k, v, r, _) => mapAll p l andalso p (k, v) andalso mapAll p r)
  fun mapExists p m = (case m of ME => false | MT (_, l, k, v, r, _) => mapExists p l orelse p (k, v) orelse mapExists p r)
  fun mapFirst m = (case m of ME => NONE | MT (_, ME, k, v, _, _) => SOME (k, v) | MT (_, l, _, _, _, _) => mapFirst l)
  (* association lists sorted by key: the fields of a row (specunify.sml rowOf) *)
  fun alistInsert (m, k, v) =
    let fun go [] = [(k, v)]
          | go ((k', v') :: rest) =
              (case compare (k, k') of
                 LESS => (k, v) :: (k', v') :: rest
               | EQUAL => (k, v) :: rest
               | GREATER => (k', v') :: go rest)
    in go m end
  fun alistFind (m, k) =
    let fun go [] = NONE
          | go ((k', v') :: rest) = if equal (k, k') then SOME v' else go rest
    in go m end
  fun alistPlus (m1, m2) = List.foldl (fn ((k, v), m) => alistInsert (m, k, v)) m1 m2

  (* sets as Con("set", sorted elements) *)
  fun setOf xs =
    let fun ins (x, []) = [x]
          | ins (x, y :: ys) = (case compare (x, y) of LESS => x :: y :: ys | EQUAL => y :: ys | GREATER => y :: ins (x, ys))
    in Con ("set", List.foldl ins [] xs) end
  fun setElems t = case deref t of Con ("set", xs) => xs | Map m => List.map #1 (mapList m) | _ => []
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

  (* the names of generated type names (TyName attributes live here): a table by number, and the list of the numbers
     for the image writer (image.sml), which saves and restores them with the counter *)
  val tynameTable : (string * int * bool) IntTable.table = IntTable.table 4096   (* id -> (name, arity, eq) *)
  val tynameIds : int list ref = ref []                                          (* newest first *)
  fun addTyName (i, info) = (IntTable.insert (tynameTable, i, info); tynameIds := i :: !tynameIds)
  fun newTyName (name, arity, eq) =
    let val i = fresh () in addTyName (i, (name, arity, eq)); Atom ("t", i) end
  fun tyNameInfo i =
    case IntTable.find (tynameTable, i) of SOME x => x | NONE => ("?", 0, false)
  fun tyNameName t = case deref t of Atom ("t", i) => #1 (tyNameInfo i) | _ => "?"
  fun arityOf t = case deref t of Atom ("t", i) => #2 (tyNameInfo i) | _ => 0
  fun setEq (t, b) =
    case deref t of
      Atom ("t", i) => (case IntTable.find (tynameTable, i) of SOME (n, a, _) => IntTable.insert (tynameTable, i, (n, a, b)) | NONE => ())
    | _ => ()
  (* the key of a type name in an overloading class (Appendix E, as the engine keeps the classes: builtins.sml): the basic
     types of the initial basis go by their name (int, word, real, char, string: basis.sml registers them), every other type
     name by its name and number, so that Int8.int (a type name `int` of the library's) is told from int *)
  val basicKeys : (int * string) list ref = ref []
  fun registerBasicKey (t, key : string) = (case deref t of Atom ("t", i) => basicKeys := (i, key) :: !basicKeys | _ => ())
  fun tyNameKey t =
    case deref t of
      Atom ("t", i) => (case List.find (fn (j, _) => i = j) (!basicKeys) of SOME (_, k) => k | NONE => #1 (tyNameInfo i) ^ "#" ^ Int.toString i)
    | _ => "?"
  fun tyNameOfKey (key : string) : term option =
    case List.find (fn (_, k) => k = key) (!basicKeys) of
      SOME (i, _) => SOME (Atom ("t", i))
    | NONE => (case List.rev (String.fields (fn c => c = #"#") key) of
                 n :: _ :: _ => (case Int.fromString n of SOME i => SOME (Atom ("t", i)) | NONE => NONE)
               | _ => NONE)
  fun keyAdmitsEq (key : string) = (case tyNameOfKey key of SOME t => (case deref t of Atom ("t", i) => #3 (tyNameInfo i) | _ => false) | NONE => false)
  fun keyName (key : string) = (case tyNameOfKey key of SOME t => tyNameName t | NONE => key)
  val refTyName : term option ref = ref NONE     (* the type name ref of the initial basis: admits equality whatever its argument (4.4) *)
  fun isRefTyName t = case !refTyName of SOME r => equal (r, t) | NONE => false
  (* the type names whose equality is of the identity of the object, whatever the arguments: ref (4.4), and the Basis
     Library's array (basis.sml registers it from the tyname line of the layer that declares it) *)
  val identityTyNames : term list ref = ref []
  fun isIdentityTyName t = isRefTyName t orelse List.exists (fn r => equal (r, t)) (!identityTyNames)

  (* the names of exception names (rule 130 binds vid to a fresh en; the oracle prints the vid of an uncaught packet):
     a table by number, and the list of the entries, newest first, for the lookup by name and the image writer *)
  val exnameTable : string IntTable.table = IntTable.table 4096
  val exnames : (int * string) list ref = ref []
  fun nameExName (t, name) = case deref t of Atom ("en", i) => (IntTable.insert (exnameTable, i, name); exnames := (i, name) :: !exnames) | _ => ()
  fun exNameName t = case deref t of Atom ("en", i) => (case IntTable.find (exnameTable, i) of SOME n => n | NONE => "en" ^ Int.toString i) | _ => "?"
  (* the exception name first registered under a vid: the initial basis's (Appendix D, and the exceptions of General that
     the primitives raise, which basis.sml finds by their vid) *)
  fun findExName (name : string) : term option =
    List.foldl (fn ((i, n), acc) => if n = name then SOME (Atom ("en", i)) else acc) NONE (!exnames)

  fun flatRow t =
    case deref t of
      Con ("row", [m, tail]) => let val kvs = (case deref m of Map kvs => mapList kvs | _ => []) val (kvs2, tl) = flatRow tail in (alistPlus (kvs, kvs2), tl) end
    | Map kvs => (mapList kvs, Con ("closed", []))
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
    | Map ME => "{}"
    | Map kvs => "{" ^ sepBy (", ", List.map (fn (k, v) => toStr (d+1, k) ^ " |-> " ^ toStr (d+1, v)) (mapList kvs)) ^ "}"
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
    | Map kvs => if mapCount kvs > 6 then "{" ^ Int.toString (mapCount kvs) ^ " entries}" else toString t
    | _ => toString t
  and mapSize t = case deref t of Map kvs => mapCount kvs | _ => 0

end
