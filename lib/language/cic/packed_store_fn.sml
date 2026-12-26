(* The store of terms as a word a node. How a word is laid out, this file knows
   and no other.

   **The word**, from its lowest bit:

       bits 0-28   low, a term or a number
       bits 29-57  high, a term, a number or a place in a side table
       bits 58-62  the tag

   | tag | node | low | high |
   |---|---|---|---|
   | 0, 1, 2 | Var, Named, Sort | its number | 0 |
   | 3, 4, 5 | Const, Ind, Con | name | instance |
   | 6 | App | function | argument |
   | 7-10 | Lam with the binder 0 to 3 | body | type |
   | 11-14 | Pi with the binder 0 to 3 | body | type |
   | 15, 16 | Lam, Pi with another binder | body | pair (binder, type) |
   | 17 | Let | body | pair (pair (binder, type), value) |
   | 18 | Proj | subject | pair (name, field) |
   | 19 | Cast | subject | pair (how, type) |
   | 20 | Apps | function | in `vectors` |
   | 21-24 | Case, Fix, CoFix, Array | 0 | in the table of its records |
   | 25, 27 | Nat, Int below 2^58 | the value, in low and high | |
   | 26, 28, 29 | Nat, Int from 2^58, Float | 0 | in `naturals`, `words` |
   | 30, 31 | Str, Bytes | 0 | in `texts` |

   A pair is a word of two such numbers, the first the higher, in a column of
   its own. A store that shares keeps each pair once too, so that its place
   stands for what is in it, and two nodes of the tags 0 to 19 are equal
   exactly when their words are.

   A constant of more than 31 bits is written as a product, which the compiler
   works out, since a word may be too narrow to have it (`wide`).

   What is made an `int` here is a field, below 2^29, a tag or a payload, below
   2^58. So `Word.toInt` has nothing to raise, and it is used and not `toIntX`
   since native code does it in line and calls C for the other.

   The hash is a parameter for the tests alone: with one that is the same for
   everything, each search has to tell nodes apart by what they say, which with
   `PackedStore`'s happens once in some billions.

   Implements: PACKED_STORE *)
functor PackedStoreFn (val hash : word -> word) :> PACKED_STORE =
struct
  type term = word
  type node = word

  type scope = {binders : int vector, body : term}

  type cases =
    {family : int, instance : int, relevance : int, params : term vector, motive : scope,
     indices : term vector option, subject : term, branches : scope vector}

  type block = {binders : int vector, types : term vector, bodies : term vector}
  type fixpoint = {decreasing : int vector, index : int, block : block}
  type cofixpoint = {index : int, block : block}
  type elements = {instance : int, elements : term vector, default : term, ty : term}

  exception Full
  exception NoPart of string * TermKind.kind

  (* ---- Words ---- *)

  (* 2^29, which no field reaches. *)
  fun fits w = w < 0wx20000000

  fun low w = Word.andb (w, 0wx1FFFFFFF)
  fun high w = Word.andb (Word.div (w, 0wx20000000), 0wx1FFFFFFF)
  fun tag w = Word.div (w, 0wx20000000 * 0wx20000000)
  fun both (h, l) = h * 0wx20000000 + l
  fun pack (t, h, l) = t * (0wx20000000 * 0wx20000000) + h * 0wx20000000 + l

  (* What a word holds beside its tag. *)
  fun payload w = Word.andb (w, 0wx20000000 * 0wx20000000 - 0w1)

  fun wide () = Word.wordSize >= 63

  (* A number of the theory's as a field. *)
  fun num i =
    let val w = Word.fromInt i
    in if fits w then w else if i < 0 then raise Domain else raise Full
    end

  (* What says that no term is there, where there is no index to ask. *)
  val missing : word = 0wx20000000

  (* ---- Stores ---- *)

  datatype store =
    Store of
      {chunks : WordChunks.chunks,                (* the nodes *)
       used : int ref,
       ranges : Word8Array.array array ref,       (* 255 for one that is in `far` *)
       far : (word * int) DynArray.t,             (* in the order of the terms *)
       most : int,
       pairs : {chunks : WordChunks.chunks, used : int ref},
       vectors : term vector DynArray.t,
       matches : cases DynArray.t,
       fixes : fixpoint DynArray.t,
       cofixes : cofixpoint DynArray.t,
       arrays : elements DynArray.t,
       naturals : IntInf.int DynArray.t,
       words : Word64.word DynArray.t,
       texts : string DynArray.t,
       index : {nodes : PlaceIndex.index, pairs : PlaceIndex.index} option}

  (* 2^29 - 1, so that no slot has all of its bits set and no place of a term
     is `missing`. *)
  val most = 536870911

  val noBytes = Word8Array.fromList []
  val noTerms : term vector = Vector.fromList []
  val noInts : int vector = Vector.fromList []
  val noScope = {binders = noInts, body = 0w0 : term}
  val noBlock = {binders = noInts, types = noTerms, bodies = noTerms}

  fun bounded {shared, most = n} =
    if n < 0 then raise Domain
    else
      let fun side none = DynArray.new (0, none)
      in
        Store {chunks = WordChunks.new (), used = ref 0,
               ranges = ref (Array.array (1, noBytes)), far = side (0w0, 0),
               most = if wide () then Int.min (n, most) else 0,
               pairs = {chunks = WordChunks.new (), used = ref 0}, vectors = side noTerms,
               matches = side {family = 0, instance = 0, relevance = 0, params = noTerms, motive = noScope,
                               indices = NONE, subject = 0w0, branches = Vector.fromList []},
               fixes = side {decreasing = noInts, index = 0, block = noBlock},
               cofixes = side {index = 0, block = noBlock},
               arrays = side {instance = 0, elements = noTerms, default = 0w0, ty = 0w0},
               naturals = side (IntInf.fromInt 0), words = side 0w0, texts = side "",
               index = if shared then SOME {nodes = PlaceIndex.new (), pairs = PlaceIndex.new ()} else NONE}
      end

  fun new {shared} = bounded {shared = shared, most = most}

  fun size (Store {used, ...}) = !used
  fun number (t : term) = Word.toInt t
  fun nth (s, i) = if 0 <= i andalso i < size s then Word.fromInt i else raise Subscript

  fun node (Store {chunks, ...}, t) = WordChunks.get (chunks, t)

  (* ---- Ranges ----

     A byte a term, in chunks as the words are. *)

  fun chunk i = Word.toInt (Word.div (i, 0w16384))
  fun offset i = Word.toInt (Word.andb (i, 0w16383))

  fun prepare (ranges, k) =
    let val n = Array.length (!ranges)
    in
      if k < n then ()
      else
        let val more = Array.array (2 * n, noBytes)
        in Array.copy {src = !ranges, dst = more, di = 0}; ranges := more
        end;
      if Word8Array.length (Array.sub (!ranges, k)) = 0
      then Array.update (!ranges, k, Word8Array.array (16384, 0w0))
      else ()
    end

  (* The range of a term that `far` has. *)
  fun farRange (far, t : word) =
    let
      fun go (lo, hi) =
        let
          val mid = (lo + hi) div 2
          val (u, r) = DynArray.sub (far, mid)
        in
          if u = t then r else if u < t then go (mid + 1, hi) else go (lo, mid)
        end
    in
      go (0, DynArray.length far)
    end

  fun range (Store {ranges, far, ...}, t) =
    let val r = Word8Array.sub (Array.sub (!ranges, chunk t), offset t)
    in if r = 0w255 then farRange (far, t) else Word8.toInt r
    end

  (* A range seen from outside k binders. *)
  fun outside (r, k) = if r > k then r - k else 0

  fun rangeAll (s, v) = Vector.foldl (fn (t, r) => Int.max (r, range (s, t))) 0 v
  fun rangeScope (s, {binders, body} : scope) = outside (range (s, body), Vector.length binders)
  fun rangeBlock (s, {binders, types, bodies} : block) =
    Int.max (rangeAll (s, types), outside (rangeAll (s, bodies), Vector.length binders))

  (* ---- Making a node ---- *)

  (* Puts a word at the end. `found` is what the index, if there is one, said
     of it, and `h` its hash. *)
  fun put (Store {chunks, used, ranges, far, most, index, ...}, w, h, found, r) =
    let
      val n = !used
      val t = Word.fromInt n
    in
      if n >= most then raise Full else ();
      WordChunks.put (chunks, t, w);
      if offset t = 0 then prepare (ranges, chunk t) else ();
      if r < 255 then Word8Array.update (Array.sub (!ranges, chunk t), offset t, Word8.fromInt r)
      else (Word8Array.update (Array.sub (!ranges, chunk t), offset t, 0w255); DynArray.push (far, (t, r)));
      case index of
        NONE => ()
      | SOME {nodes, ...} => PlaceIndex.enter (nodes, found, h, t);
      used := n + 1;
      t
    end
    handle Size => raise Full

  (* Where a node is that its word tells whole. *)
  fun look (Store {chunks, index, ...}, w) =
    case index of
      NONE => missing
    | SOME {nodes, ...} => PlaceIndex.find (nodes, hash w, fn x => WordChunks.get (chunks, x) = w)

  fun pair (Store {pairs = {chunks, used}, index, ...}, a, b) =
    let
      val w = both (a, b)
      fun add () =
        let val i = Word.fromInt (!used)
        in
          if fits i then () else raise Full;
          WordChunks.put (chunks, i, w) handle Size => raise Full;
          used := !used + 1; i
        end
    in
      case index of
        NONE => add ()
      | SOME {pairs, ...} =>
          let
            val h = hash w
            val x = PlaceIndex.find (pairs, h, fn x => WordChunks.get (chunks, x) = w)
          in
            if fits x then x
            else let val i = add () in PlaceIndex.enter (pairs, x, h, i) handle Size => raise Full; i end
          end
    end

  fun pairOf (Store {pairs = {chunks, ...}, ...}, i) = WordChunks.get (chunks, i)

  (* A node without children, and one of two. *)
  fun leaf (s, w, r) =
    let val t = look (s, w) in if fits t then t else put (s, w, hash w, t, r) end

  fun app' (s, f, a) =
    let
      val w = pack (0w6, a, f)
      val t = look (s, w)
    in
      if fits t then t else put (s, w, hash w, t, Int.max (range (s, f), range (s, a)))
    end

  fun bind (s, w, ty, b) =
    let val t = look (s, w)
    in
      if fits t then t
      else put (s, w, hash w, t, Int.max (range (s, ty), outside (range (s, b), 1)))
    end

  fun lam (s, x, ty, b) =
    let val x = num x
    in bind (s, if x < 0w4 then pack (0w7 + x, ty, b) else pack (0w15, pair (s, x, ty), b), ty, b)
    end

  fun pi (s, x, ty, b) =
    let val x = num x
    in bind (s, if x < 0w4 then pack (0w11 + x, ty, b) else pack (0w16, pair (s, x, ty), b), ty, b)
    end

  fun letIn (s, x, ty, v, b) =
    let
      val w = pack (0w17, pair (s, pair (s, num x, ty), v), b)
      val t = look (s, w)
    in
      if fits t then t
      else put (s, w, hash w, t,
                Int.max (Int.max (range (s, ty), range (s, v)), outside (range (s, b), 1)))
    end

  fun var (s, i) = leaf (s, num i, i + 1)
  fun named (s, x) = leaf (s, pack (0w1, 0w0, num x), 0)
  fun sort (s, u) = leaf (s, pack (0w2, 0w0, num u), 0)
  fun const (s, c, us) = leaf (s, pack (0w3, num us, num c), 0)
  fun ind (s, i, us) = leaf (s, pack (0w4, num us, num i), 0)
  fun con (s, c, us) = leaf (s, pack (0w5, num us, num c), 0)

  fun proj (s, p, i, t) =
    let val p = num p val i = num i
    in leaf (s, pack (0w18, pair (s, p, i), t), range (s, t))
    end

  fun cast (s, how, t, ty) =
    leaf (s, pack (0w19, pair (s, num how, ty), t), Int.max (range (s, t), range (s, ty)))

  (* ---- Nodes of the side tables ----

     A hash of all that the node says, one number after the other. *)

  fun also (w, h) = hash (Word.xorb (h, w))
  fun alsoInt (i, h) = also (Word.fromInt i, h)
  fun alsoAll (v, h) = Vector.foldl also (alsoInt (Vector.length v, h)) v
  fun alsoInts (v, h) = Vector.foldl alsoInt (alsoInt (Vector.length v, h)) v
  fun alsoScope ({binders, body} : scope, h) = also (body, alsoInts (binders, h))
  fun alsoBlock ({binders, types, bodies} : block, h) = alsoAll (bodies, alsoAll (types, alsoInts (binders, h)))
  fun alsoText (s, h) = CharVector.foldl (fn (c, h) => alsoInt (Char.ord c, h)) (alsoInt (String.size s, h)) s

  fun hashCases ({family, instance, relevance, params, motive, indices, subject, branches} : cases, h) =
    let
      val h = alsoInt (relevance, alsoInt (instance, alsoInt (family, h)))
      val h = alsoScope (motive, alsoAll (params, h))
      val h = case indices of NONE => alsoInt (0, h) | SOME v => alsoInt (1, alsoAll (v, h))
    in
      Vector.foldl alsoScope (also (subject, h)) branches
    end
  fun hashFix ({decreasing, index, block} : fixpoint, h) = alsoBlock (block, alsoInt (index, alsoInts (decreasing, h)))
  fun hashCofix ({index, block} : cofixpoint, h) = alsoBlock (block, alsoInt (index, h))
  fun hashElements ({instance, elements, default, ty} : elements, h) =
    also (ty, also (default, alsoAll (elements, alsoInt (instance, h))))
  (* its lowest bits and how long it is *)
  fun hashNatural (n, h) = alsoInt (IntInf.log2 n, also (Word.fromLargeInt n, h))
  fun hashWord64 (w, h) =
    also (Word.fromLarge (Word64.toLarge w), also (Word.fromLarge (Word64.toLarge (Word64.>> (w, 0w32))), h))

  (* The hash of a node by its word: what the maker had, made again. *)
  fun hashOf (Store {vectors, matches, fixes, cofixes, arrays, naturals, words, texts, ...}, w) =
    let
      val start = hash (pack (tag w, 0w0, low w))
      fun of' (f, side) = f (DynArray.sub (side, Word.toInt (high w)), start)
    in
      case Word.toInt (tag w) of
        20 => of' (alsoAll, vectors)
      | 21 => of' (hashCases, matches)
      | 22 => of' (hashFix, fixes)
      | 23 => of' (hashCofix, cofixes)
      | 24 => of' (hashElements, arrays)
      | 26 => of' (hashNatural, naturals)
      | 28 => of' (hashWord64, words)
      | 29 => of' (hashWord64, words)
      | 30 => of' (alsoText, texts)
      | 31 => of' (alsoText, texts)
      | _ => hash w
    end

  (* The node of the tag t whose low part is l and whose record x is in the
     table `side`, where `f` hashes a record. *)
  fun record (s as Store {chunks, index, ...}, t, l, side, f, x, r) =
    let
      fun add (h, found) =
        let val i = Word.fromInt (DynArray.length side)
        in
          DynArray.push (side, x) handle Size => raise Full;
          put (s, pack (t, i, l), h, found, r ())
        end
    in
      case index of
        NONE => add (0w0, missing)
      | SOME {nodes, ...} =>
          let
            val h = f (x, hash (pack (t, 0w0, l)))
            fun same i =
              let val w = WordChunks.get (chunks, i)
              in tag w = t andalso low w = l andalso DynArray.sub (side, Word.toInt (high w)) = x
              end
            val found = PlaceIndex.find (nodes, h, same)
          in
            if fits found then found else add (h, found)
          end
    end

  fun apps (s as Store {vectors, ...}, f, v) =
    case Vector.length v of
      0 => raise Domain
    | 1 => app' (s, f, Vector.sub (v, 0))
    | _ => record (s, 0w20, f, vectors, alsoAll, v, fn () => Int.max (range (s, f), rangeAll (s, v)))

  (* The theory's numbers in a record are kept as they are. *)
  fun ok i = if i < 0 then raise Domain else ()
  fun oks v = Vector.app ok v

  fun okBlock (index, {binders, types, bodies} : block) =
    let val n = Vector.length binders
    in
      oks binders;
      if Vector.length types = n andalso Vector.length bodies = n
         andalso 0 <= index andalso index < n
      then ()
      else raise Domain
    end

  fun cases (s as Store {matches, ...},
             c as {family, instance, relevance, params, motive, indices, subject, branches} : cases) =
    (app ok [family, instance, relevance];
     oks (#binders motive);
     Vector.app (oks o #binders) branches;
     record (s, 0w21, 0w0, matches, hashCases, c,
             fn () =>
               Vector.foldl (fn (b, r) => Int.max (r, rangeScope (s, b)))
                 (Int.max (Int.max (rangeAll (s, params), rangeScope (s, motive)),
                           Int.max (case indices of NONE => 0 | SOME v => rangeAll (s, v), range (s, subject))))
                 branches))

  fun fix (s as Store {fixes, ...}, f as {decreasing, index, block} : fixpoint) =
    (okBlock (index, block);
     oks decreasing;
     if Vector.length decreasing = Vector.length (#binders block)
     then record (s, 0w22, 0w0, fixes, hashFix, f, fn () => rangeBlock (s, block))
     else raise Domain)

  fun cofix (s as Store {cofixes, ...}, f as {index, block} : cofixpoint) =
    (okBlock (index, block); record (s, 0w23, 0w0, cofixes, hashCofix, f, fn () => rangeBlock (s, block)))

  fun array (s as Store {arrays, ...}, a as {instance, elements, default, ty} : elements) =
    (ok instance;
     record (s, 0w24, 0w0, arrays, hashElements, a,
             fn () => Int.max (rangeAll (s, elements), Int.max (range (s, default), range (s, ty)))))

  (* 2^58, the first number that the payload of a word does not hold. *)
  val tooLong = IntInf.<< (IntInf.fromInt 1, 0w58)

  fun nat (s as Store {naturals, ...}, n) =
    if IntInf.< (n, IntInf.fromInt 0) then raise Domain
    else if IntInf.< (n, tooLong) then leaf (s, pack (0w25, 0w0, 0w0) + Word.fromLargeInt n, 0)
    else record (s, 0w26, 0w0, naturals, hashNatural, n, fn () => 0)

  fun word63 (s as Store {words, ...}, w : Word64.word) =
    if Word64.>> (w, 0w58) = 0w0 then leaf (s, pack (0w27, 0w0, 0w0) + Word.fromLarge (Word64.toLarge w), 0)
    else if Word64.>> (w, 0w63) = 0w0 then record (s, 0w28, 0w0, words, hashWord64, w, fn () => 0)
    else raise Domain

  fun float (s as Store {words, ...}, w) = record (s, 0w29, 0w0, words, hashWord64, w, fn () => 0)
  fun str (s as Store {texts, ...}, x) = record (s, 0w30, 0w0, texts, alsoText, x, fn () => 0)
  fun bytes (s as Store {texts, ...}, x) = record (s, 0w31, 0w0, texts, alsoText, x, fn () => 0)

  (* A store that shares has the node already. *)
  fun copy (s as Store {index, ...}, t) =
    case index of
      SOME _ => t
    | NONE => put (s, node (s, t), 0w0, missing, range (s, t))

  (* ---- Asking a node ---- *)

  val kinds =
    let open TermKind
    in
      Vector.fromList
        [Var, Named, Sort, Const, Ind, Con, App, Lam, Lam, Lam, Lam, Pi, Pi, Pi, Pi, Lam, Pi, Let, Proj, Cast,
         Apps, Case, Fix, CoFix, Array, Nat, Nat, Int, Int, Float, Str, Bytes]
    end

  fun kind n = Vector.sub (kinds, Word.toInt (tag n))

  (* A function or a product with its type in the word: of a tag below 15. *)
  fun near n = n < 0w15 * (0wx20000000 * 0wx20000000)

  fun index (_ : store, n) = Word.toInt (low n)
  fun universe (_ : store, n) = Word.toInt (low n)

  fun name (s, n) =
    Word.toInt (if n < 0w6 * (0wx20000000 * 0wx20000000) then low n else high (pairOf (s, high n)))
  fun instance (_ : store, n) = Word.toInt (high n)

  fun function (_ : store, n) = low n
  fun argument (_ : store, n) = high n
  fun arguments (Store {vectors, ...}, n) = DynArray.sub (vectors, Word.toInt (high n))

  (* The pair of a binder and its type, which a `let` has inside another. *)
  fun binding (s, n) =
    let val p = pairOf (s, high n)
    in if tag n = 0w17 then pairOf (s, high p) else p
    end

  fun binder (s, n) =
    let val t = tag n
    in Word.toInt (if t < 0w11 then t - 0w7 else if t < 0w15 then t - 0w11 else high (binding (s, n)))
    end

  fun ty (s, n) = if near n then high n else low (binding (s, n))
  fun value (s, n) = low (pairOf (s, high n))
  fun body (_ : store, n) = low n

  fun field (s, n) = Word.toInt (low (pairOf (s, high n)))
  fun subject (_ : store, n) = low n
  fun how (s, n) = Word.toInt (high (pairOf (s, high n)))

  fun match (Store {matches, ...}, n) = DynArray.sub (matches, Word.toInt (high n))
  fun fixpoint (Store {fixes, ...}, n) = DynArray.sub (fixes, Word.toInt (high n))
  fun cofixpoint (Store {cofixes, ...}, n) = DynArray.sub (cofixes, Word.toInt (high n))
  fun elements (Store {arrays, ...}, n) = DynArray.sub (arrays, Word.toInt (high n))

  fun natural (Store {naturals, ...}, n) =
    if tag n = 0w25 then IntInf.fromInt (Word.toInt (payload n))
    else DynArray.sub (naturals, Word.toInt (high n))

  fun word (Store {words, ...}, n) =
    if tag n = 0w27 then Word64.fromLarge (Word.toLarge (payload n))
    else DynArray.sub (words, Word.toInt (high n))

  fun text (Store {texts, ...}, n) = DynArray.sub (texts, Word.toInt (high n))

  fun subterms f (s, n) =
    let
      fun all v = Vector.app (fn t => f (0, t)) v
      fun scope ({binders, body} : scope) = f (Vector.length binders, body)
      fun block ({binders, types, bodies} : block) =
        (all types; Vector.app (fn t => f (Vector.length binders, t)) bodies)
    in
      case kind n of
        TermKind.App => (f (0, function (s, n)); f (0, argument (s, n)))
      | TermKind.Apps => (f (0, function (s, n)); all (arguments (s, n)))
      | TermKind.Lam => (f (0, ty (s, n)); f (1, body (s, n)))
      | TermKind.Pi => (f (0, ty (s, n)); f (1, body (s, n)))
      | TermKind.Let => (f (0, ty (s, n)); f (0, value (s, n)); f (1, body (s, n)))
      | TermKind.Proj => f (0, subject (s, n))
      | TermKind.Cast => (f (0, subject (s, n)); f (0, ty (s, n)))
      | TermKind.Case =>
          let val {params, motive, indices, subject, branches, ...} = match (s, n)
          in
            all params; scope motive;
            case indices of NONE => () | SOME v => all v;
            f (0, subject); Vector.app scope branches
          end
      | TermKind.Fix => block (#block (fixpoint (s, n)))
      | TermKind.CoFix => block (#block (cofixpoint (s, n)))
      | TermKind.Array =>
          let val {elements, default, ty, ...} = elements (s, n)
          in all elements; f (0, default); f (0, ty)
          end
      | _ => ()
    end

  (* ---- Letting terms go ---- *)

  (* How long each table was. *)
  type mark =
    {nodes : int, far : int, pairs : int, vectors : int, matches : int, fixes : int, cofixes : int,
     arrays : int, naturals : int, words : int, texts : int}

  fun mark (Store {used, far, pairs, vectors, matches, fixes, cofixes, arrays, naturals, words, texts, ...}) =
    {nodes = !used, far = DynArray.length far, pairs = !(#used pairs), vectors = DynArray.length vectors,
     matches = DynArray.length matches, fixes = DynArray.length fixes, cofixes = DynArray.length cofixes,
     arrays = DynArray.length arrays, naturals = DynArray.length naturals, words = DynArray.length words,
     texts = DynArray.length texts}

  fun release (s as Store {used, far, pairs, vectors, matches, fixes, cofixes, arrays, naturals, words, texts,
                           index, chunks, ...}, m : mark) =
    let
      (* from the last back to the first after the mark *)
      fun forget (chunks, index, hash, i, first) =
        if i < first then ()
        else
          let val x = Word.fromInt i
          in PlaceIndex.remove (index, hash (WordChunks.get (chunks, x)), x); forget (chunks, index, hash, i - 1, first)
          end
    in
      if #nodes m > !used then raise Domain else ();
      case index of
        NONE => ()
      | SOME {nodes = n, pairs = p} =>
          (forget (chunks, n, fn w => hashOf (s, w), !used - 1, #nodes m);
           forget (#chunks pairs, p, hash, !(#used pairs) - 1, #pairs m));
      used := #nodes m;
      #used pairs := #pairs m;
      DynArray.truncate (far, #far m);
      DynArray.truncate (vectors, #vectors m);
      DynArray.truncate (matches, #matches m);
      DynArray.truncate (fixes, #fixes m);
      DynArray.truncate (cofixes, #cofixes m);
      DynArray.truncate (arrays, #arrays m);
      DynArray.truncate (naturals, #naturals m);
      DynArray.truncate (words, #words m);
      DynArray.truncate (texts, #texts m)
    end

  (* The signature's names for two makers that the code above needs otherwise. *)
  val app = app'
  val int = word63
end
