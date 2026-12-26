(* The store of terms written to be read: a node is a value of a datatype, and
   the store is a growing array of them. It is what a store made for speed is
   compared with, so nothing here is clever: each part is a pattern on the
   node, and each question is answered by looking.

   Implements: TERM_STORE *)
structure PlainStore :> TERM_STORE =
struct
  type term = int

  type scope = {binders : int vector, body : term}

  type cases =
    {family : int, instance : int, relevance : int, params : term vector, motive : scope,
     indices : term vector option, subject : term, branches : scope vector}

  type block = {binders : int vector, types : term vector, bodies : term vector}

  type fixpoint = {decreasing : int vector, index : int, block : block}

  type cofixpoint = {index : int, block : block}

  type elements = {instance : int, elements : term vector, default : term, ty : term}

  datatype node =
      Var of int
    | Named of int
    | Sort of int
    | Const of int * int
    | Ind of int * int
    | Con of int * int
    | App of term * term
    | Apps of term * term vector
    | Lam of int * term * term
    | Pi of int * term * term
    | Let of int * term * term * term
    | Proj of int * int * term
    | Cast of int * term * term
    | Case of cases
    | Fix of fixpoint
    | CoFix of cofixpoint
    | Array of elements
    | Nat of IntInf.int
    | Int of Word64.word
    | Float of Word64.word
    | Str of string
    | Bytes of string

  exception Full
  exception NoPart of string * TermKind.kind

  (* ---- The table of a store that shares ---- *)

  val int = Hash.int
  val ints = Hash.vector Hash.int

  fun hashes ws = List.foldl Hash.combine Hash.seed ws

  (* A word as its two halves, whatever the width of an int. *)
  fun hashWord w =
    Hash.combine (Word32.fromLarge (Word64.toLarge w),
                  Word32.fromLarge (Word64.toLarge (Word64.>> (w, 0w32))))

  fun hashBlock {binders, types, bodies} = hashes [ints binders, ints types, ints bodies]

  fun hashScope {binders, body} = Hash.combine (ints binders, int body)

  (* The first number tells the kinds apart. *)
  fun hashNode n =
    case n of
      Var i => hashes [int 1, int i]
    | Named x => hashes [int 2, int x]
    | Sort u => hashes [int 3, int u]
    | Const (c, us) => hashes [int 4, int c, int us]
    | Ind (i, us) => hashes [int 5, int i, int us]
    | Con (c, us) => hashes [int 6, int c, int us]
    | App (f, a) => hashes [int 7, int f, int a]
    | Apps (f, v) => hashes [int 8, int f, ints v]
    | Lam (x, ty, b) => hashes [int 9, int x, int ty, int b]
    | Pi (x, ty, b) => hashes [int 10, int x, int ty, int b]
    | Let (x, ty, v, b) => hashes [int 11, int x, int ty, int v, int b]
    | Proj (p, i, t) => hashes [int 12, int p, int i, int t]
    | Cast (how, t, ty) => hashes [int 13, int how, int t, int ty]
    | Case {family, instance, relevance, params, motive, indices, subject, branches} =>
        hashes [int 14, int family, int instance, int relevance, ints params, hashScope motive,
                (case indices of NONE => int 0 | SOME v => ints v), int subject,
                Hash.vector hashScope branches]
    | Fix {decreasing, index, block} =>
        hashes [int 15, ints decreasing, int index, hashBlock block]
    | CoFix {index, block} => hashes [int 16, int index, hashBlock block]
    | Array {instance, elements, default, ty} =>
        hashes [int 17, int instance, ints elements, int default, int ty]
    | Nat n => hashes [int 18, Hash.string (IntInf.fmt StringCvt.HEX n)]
    | Int w => hashes [int 19, hashWord w]
    | Float w => hashes [int 20, hashWord w]
    | Str s => hashes [int 21, Hash.string s]
    | Bytes s => hashes [int 22, Hash.string s]

  structure Table =
    HashTableFn (struct
                   type hash_key = node
                   val hash = hashNode
                   fun same (a : node, b) = a = b
                 end)

  (* ---- Stores ---- *)

  (* A node with its range. *)
  type cell = {node : node, range : int}

  type store = {cells : cell DynArray.t, table : term Table.table option}

  type mark = int

  fun new {shared} : store =
    {cells = DynArray.new (1024, {node = Var 0, range = 1}),
     table = if shared then SOME (Table.new 1024) else NONE}

  fun size ({cells, ...} : store) = DynArray.length cells

  fun number (t : term) = t

  fun nth (s, i) = if 0 <= i andalso i < size s then i else raise Subscript

  fun cell ({cells, ...} : store, t) = DynArray.sub (cells, t)

  fun node (s, t) = #node (cell (s, t))

  fun range (s, t) = #range (cell (s, t))

  fun mark s = size s

  fun release (s as {cells, table}, m) =
    let
      fun forget i =
        if i < m then ()
        else (case table of
                NONE => ()
              | SOME tab => ignore (Table.remove (tab, node (s, i)));
              forget (i - 1))
    in
      if m > size s then raise Domain
      else (forget (size s - 1); DynArray.truncate (cells, m))
    end

  (* ---- The children of a node ---- *)

  (* A child is with how many of the node's binders it is under. *)
  fun childrenOf n : (int * term) list =
    let
      fun list v = Vector.foldr (op ::) [] v
      fun outside v = map (fn t => (0, t)) (list v)
      fun scope {binders, body} = (Vector.length binders, body)
      fun block {binders, types, bodies} =
        outside types @ map (fn t => (Vector.length binders, t)) (list bodies)
    in
      case n of
        App (f, a) => [(0, f), (0, a)]
      | Apps (f, v) => (0, f) :: outside v
      | Lam (_, ty, b) => [(0, ty), (1, b)]
      | Pi (_, ty, b) => [(0, ty), (1, b)]
      | Let (_, ty, v, b) => [(0, ty), (0, v), (1, b)]
      | Proj (_, _, t) => [(0, t)]
      | Cast (_, t, ty) => [(0, t), (0, ty)]
      | Case {params, motive, indices, subject, branches, ...} =>
          outside params @ [scope motive]
          @ (case indices of NONE => [] | SOME v => outside v)
          @ (0, subject) :: map scope (list branches)
      | Fix {block = b, ...} => block b
      | CoFix {block = b, ...} => block b
      | Array {elements, default, ty, ...} => outside elements @ [(0, default), (0, ty)]
      | _ => []
    end

  fun subterms f (_ : store, n) = app f (childrenOf n)

  (* ---- Making terms ---- *)

  fun rangeOf (s, n) =
    case n of
      Var i => i + 1
    | _ => List.foldl (fn ((k, t), r) => Int.max (r, range (s, t) - k)) 0 (childrenOf n)

  fun append (s as {cells, ...} : store, n) =
    let
      val t = size s
    in
      DynArray.push (cells, {node = n, range = rangeOf (s, n)});
      t
    end
    (* a variable whose distance has no successor, or an array at its longest *)
    handle Overflow => raise Full | Size => raise Full

  fun make (s as {table, ...} : store, n) =
    case table of
      NONE => append (s, n)
    | SOME tab =>
        case Table.find (tab, n) of
          SOME t => t
        | NONE =>
            let val t = append (s, n)
            in Table.insert (tab, n, t); t
            end

  fun copy (s, t) = make (s, node (s, t))

  (* A number of the theory's is not negative. *)
  fun ok i = if i < 0 then raise Domain else i
  fun oks v = (Vector.app (ignore o ok) v; v)

  fun okScope (c as {binders, ...} : scope) = (oks binders; c)

  fun okBlock (index, {binders, types, bodies} : block) =
    let val n = Vector.length binders
    in
      oks binders;
      if Vector.length types = n andalso Vector.length bodies = n
         andalso 0 <= index andalso index < n
      then ()
      else raise Domain
    end

  fun var (s, i) = make (s, Var (ok i))
  fun named (s, x) = make (s, Named (ok x))
  fun sort (s, u) = make (s, Sort (ok u))
  fun const (s, c, us) = make (s, Const (ok c, ok us))
  fun ind (s, i, us) = make (s, Ind (ok i, ok us))
  fun con (s, c, us) = make (s, Con (ok c, ok us))
  fun app' (s, f, a) = make (s, App (f, a))

  fun apps (s, f, v) =
    case Vector.length v of
      0 => raise Domain
    | 1 => app' (s, f, Vector.sub (v, 0))
    | _ => make (s, Apps (f, v))

  fun lam (s, x, ty, b) = make (s, Lam (ok x, ty, b))
  fun pi (s, x, ty, b) = make (s, Pi (ok x, ty, b))
  fun letIn (s, x, ty, v, b) = make (s, Let (ok x, ty, v, b))
  fun proj (s, p, i, t) = make (s, Proj (ok p, ok i, t))
  fun cast (s, how, t, ty) = make (s, Cast (ok how, t, ty))

  fun cases (s, c as {family, instance, relevance, motive, branches, ...} : cases) =
    (app (ignore o ok) [family, instance, relevance];
     app (ignore o okScope) (motive :: Vector.foldr (op ::) [] branches);
     make (s, Case c))

  fun fix (s, f as {decreasing, index, block} : fixpoint) =
    (okBlock (index, block);
     oks decreasing;
     if Vector.length decreasing = Vector.length (#binders block) then make (s, Fix f)
     else raise Domain)

  fun cofix (s, f as {index, block} : cofixpoint) =
    (okBlock (index, block); make (s, CoFix f))

  fun array (s, a as {instance, ...} : elements) = (ok instance; make (s, Array a))

  fun nat (s, n) = if IntInf.< (n, IntInf.fromInt 0) then raise Domain else make (s, Nat n)

  fun word63 (s, w) = if Word64.>> (w, 0w63) = 0w0 then make (s, Int w) else raise Domain

  fun float (s, w) = make (s, Float w)
  fun str (s, x) = make (s, Str x)
  fun bytes (s, x) = make (s, Bytes x)

  (* ---- Asking a node ---- *)

  fun kind n =
    case n of
      Var _ => TermKind.Var
    | Named _ => TermKind.Named
    | Sort _ => TermKind.Sort
    | Const _ => TermKind.Const
    | Ind _ => TermKind.Ind
    | Con _ => TermKind.Con
    | App _ => TermKind.App
    | Apps _ => TermKind.Apps
    | Lam _ => TermKind.Lam
    | Pi _ => TermKind.Pi
    | Let _ => TermKind.Let
    | Proj _ => TermKind.Proj
    | Cast _ => TermKind.Cast
    | Case _ => TermKind.Case
    | Fix _ => TermKind.Fix
    | CoFix _ => TermKind.CoFix
    | Array _ => TermKind.Array
    | Nat _ => TermKind.Nat
    | Int _ => TermKind.Int
    | Float _ => TermKind.Float
    | Str _ => TermKind.Str
    | Bytes _ => TermKind.Bytes

  fun none (part, n) = raise NoPart (part, kind n)

  fun index (_ : store, n) = case n of Var i => i | _ => none ("index", n)

  fun universe (_ : store, n) = case n of Sort u => u | _ => none ("universe", n)

  fun name (_ : store, n) =
    case n of
      Named x => x
    | Const (c, _) => c
    | Ind (i, _) => i
    | Con (c, _) => c
    | Proj (p, _, _) => p
    | _ => none ("name", n)

  fun instance (_ : store, n) =
    case n of
      Const (_, us) => us
    | Ind (_, us) => us
    | Con (_, us) => us
    | _ => none ("instance", n)

  fun function (_ : store, n) =
    case n of
      App (f, _) => f
    | Apps (f, _) => f
    | _ => none ("function", n)

  fun argument (_ : store, n) = case n of App (_, a) => a | _ => none ("argument", n)

  fun arguments (_ : store, n) = case n of Apps (_, v) => v | _ => none ("arguments", n)

  fun binder (_ : store, n) =
    case n of
      Lam (x, _, _) => x
    | Pi (x, _, _) => x
    | Let (x, _, _, _) => x
    | _ => none ("binder", n)

  fun ty (_ : store, n) =
    case n of
      Lam (_, t, _) => t
    | Pi (_, t, _) => t
    | Let (_, t, _, _) => t
    | Cast (_, _, t) => t
    | _ => none ("ty", n)

  fun value (_ : store, n) = case n of Let (_, _, v, _) => v | _ => none ("value", n)

  fun body (_ : store, n) =
    case n of
      Lam (_, _, b) => b
    | Pi (_, _, b) => b
    | Let (_, _, _, b) => b
    | _ => none ("body", n)

  fun field (_ : store, n) = case n of Proj (_, i, _) => i | _ => none ("field", n)

  fun subject (_ : store, n) =
    case n of
      Proj (_, _, t) => t
    | Cast (_, t, _) => t
    | _ => none ("subject", n)

  fun how (_ : store, n) = case n of Cast (h, _, _) => h | _ => none ("how", n)

  fun match (_ : store, n) = case n of Case c => c | _ => none ("match", n)

  fun fixpoint (_ : store, n) = case n of Fix f => f | _ => none ("fixpoint", n)

  fun cofixpoint (_ : store, n) = case n of CoFix f => f | _ => none ("cofixpoint", n)

  fun elements (_ : store, n) = case n of Array a => a | _ => none ("elements", n)

  fun natural (_ : store, n) = case n of Nat i => i | _ => none ("natural", n)

  fun word (_ : store, n) =
    case n of
      Int w => w
    | Float w => w
    | _ => none ("word", n)

  fun text (_ : store, n) =
    case n of
      Str x => x
    | Bytes x => x
    | _ => none ("text", n)

  (* The signature's names for two makers that the code above needs otherwise. *)
  val app = app'
  val int = word63
end
