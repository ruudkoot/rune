(* What an export of Lean holds: a line for each question, a word for the
   question and then the answer. The lines and their order are the same for
   every file, but for the classes of the last two counts, of which those
   without a member are left out. `rtt check --read-only` prints them, and
   docs/rtt.md says what each is. *)
structure LeanCensus =
struct
  structure S = TermStore
  structure D = LeanDecl

  (* An array of reals that grows, of the tree sizes, which pass every int. *)
  structure Reals =
  struct
    fun new () = ref (RealArray.array (1024, 0.0))
    fun sub (a, i) = RealArray.sub (!a, i)
    fun update (a, i, x) =
      (if i < RealArray.length (!a) then ()
       else
         let val larger = RealArray.array (2 * i, 0.0)
         in RealArray.copy {src = !a, dst = larger, di = 0}; a := larger
         end;
       RealArray.update (!a, i, x))
  end

  fun bump (a, i, by) =
    (while DynArray.length a <= i do DynArray.push (a, 0); DynArray.update (a, i, DynArray.sub (a, i) + by))

  (* How many bits `n` has, 0 for 0. *)
  fun bitsOf n = if n = 0 then 0 else IntInf.log2 n + 1

  (* The largest of what it was shown, and the first name it was shown with. *)
  fun record () = ref (0.0, "-")
  fun show (r, x : real, name) = if x > #1 (!r) then r := (x, name ()) else ()

  val kinds =
    [TermKind.Var, TermKind.Sort, TermKind.Const, TermKind.App, TermKind.Lam, TermKind.Pi, TermKind.Let,
     TermKind.Proj, TermKind.Nat, TermKind.Str, TermKind.Bytes]

  fun lines ({terms, names, levels} : LeanExport.tables, export) =
    let
      (* ---- By term ----

         `size` is that of the term written out as a tree, `depth` how many
         binders there are at most around one of its variables or leaves, and
         `last` the last declaration in which the term is used, or the one
         before which it was given. *)
      val size = Reals.new ()
      val depth = DynArray.new (1024, 0)
      val last = DynArray.new (1024, 0)
      val needed = DynArray.new (1024, false)

      val ofKind = map (fn k => (k, ref 0)) kinds
      val naturals = DynArray.new (4, 0)      (* by bits, 32 a class *)
      val largestNatural = ref 0
      val largestIndex = ref 0
      val largestLevel = ref 0

      (* ---- By declaration, of which `now` is the number, from 1 ---- *)
      val now = ref 0
      val seen = ref 0                        (* how many terms were looked at *)
      val fresh = DynArray.new (32, 0)        (* by how many were new, a power of two a class *)
      val changes = DynArray.new (1024, 0)    (* how many more terms are in use at a declaration *)
      val beforeTheorems = ref 0
      val total = ref 0.0
      val widest = record ()
      val deepest = record ()
      val newest = record ()

      fun count r = r := !r + 1
      fun raiseTo (r, n) = if n > !r then r := n else ()

      fun levelSize l =
        case LeanLevel.view (levels, l) of
          LeanLevel.Zero => 1
        | LeanLevel.Param _ => 1
        | LeanLevel.Succ l => 1 + levelSize l
        | LeanLevel.Max (a, b) => 1 + levelSize a + levelSize b
        | LeanLevel.IMax (a, b) => 1 + levelSize a + levelSize b

      fun look i =
        let
          val n = S.node (terms, S.nth (terms, i))
          val kind = S.kind n
          val tree = ref 1.0
          val under = ref 0
          fun child (binders, t) =
            let val t = S.number t
            in
              tree := !tree + Reals.sub (size, t);
              raiseTo (under, binders + DynArray.sub (depth, t));
              DynArray.update (last, t, !now)
            end
        in
          count (#2 (valOf (List.find (fn (k, _) => k = kind) ofKind)));
          S.subterms child (terms, n);
          Reals.update (size, i, !tree);
          DynArray.push (depth, !under);
          DynArray.push (last, !now);
          DynArray.push (needed, false);
          bump (changes, !now, 1);
          case kind of
            TermKind.Var => raiseTo (largestIndex, S.index (terms, n))
          | TermKind.Sort => raiseTo (largestLevel, levelSize (LeanLevel.nth (levels, S.universe (terms, n))))
          | TermKind.Const =>
              Vector.app (fn l => raiseTo (largestLevel, levelSize l))
                (LeanLevel.levelsOf (levels, LeanLevel.nthInstance (levels, S.instance (terms, n))))
          | TermKind.Nat =>
              let val bits = bitsOf (S.natural (terms, n))
              in bump (naturals, bits div 32, 1); raiseTo (largestNatural, bits)
              end
          | _ => ()
        end

      (* The terms given since the last time. *)
      fun lookOn () = while !seen < S.size terms do (look (!seen); count seen)

      (* All of `t` is needed by a declaration that comes later, perhaps. *)
      fun need t =
        if DynArray.sub (needed, S.number t) then ()
        else
          (DynArray.update (needed, S.number t, true);
           S.subterms (fn (_, t) => need t) (terms, S.node (terms, t)))

      fun declaration d =
        let
          val before' = !seen
          val () = (count now; lookOn ())
          val new = !seen - before'
          fun name () = Names.toString (names, #name (D.constant d))

          (* A term that `d` names itself. *)
          fun root t =
            let val i = S.number t
            in
              DynArray.update (last, i, !now);
              total := !total + Reals.sub (size, i);
              show (widest, Reals.sub (size, i), name);
              show (deepest, Real.fromInt (DynArray.sub (depth, i)), name)
            end
          fun kept t = (need t; root t)
        in
          bump (fresh, bitsOf (IntInf.fromInt new), 1);
          show (newest, Real.fromInt new, name);
          case d of
            D.Axiom {constant, ...} => kept (#ty constant)
          | D.Quotient {constant, ...} => kept (#ty constant)
          | D.Definition {constant, value, ...} => (kept (#ty constant); kept value)
          | D.Theorem {constant, value, ...} =>
              (kept (#ty constant); root value; beforeTheorems := !beforeTheorems + new)
          | D.Opaque {constant, value, ...} => (kept (#ty constant); root value)
          | D.Inductive {types, constructors, recursors} =>
              (app (fn {constant, ...} : D.inductive => kept (#ty constant)) types;
               app (fn {constant, ...} : D.constructor => kept (#ty constant)) constructors;
               app (fn {constant, ...} : D.recursor => kept (#ty constant)) recursors;
               app (fn {rules, ...} : D.recursor => app (fn {value, ...} => kept value) rules) recursors)
        end

      val axioms = ref 0
      val definitions = ref 0
      val theorems = ref 0
      val opaques = ref 0
      val quotients = ref 0
      val blocks = ref 0
      val mutual = ref 0
      val nested = ref 0
      val constructorCount = ref 0
      val recursorCount = ref 0
      val ruleCount = ref 0

      fun tally d =
        case d of
          D.Axiom _ => count axioms
        | D.Definition _ => count definitions
        | D.Theorem _ => count theorems
        | D.Opaque _ => count opaques
        | D.Quotient _ => count quotients
        | D.Inductive {types, constructors, recursors} =>
            (count blocks;
             if length types > 1 then count mutual else ();
             if List.exists (fn t : D.inductive => #nested t > 0) types then count nested else ();
             constructorCount := !constructorCount + length constructors;
             recursorCount := !recursorCount + length recursors;
             app (fn r : D.recursor => ruleCount := !ruleCount + length (#rules r)) recursors)

      fun read () =
        case LeanExport.next export of
          SOME d => (declaration d; tally d; read ())
        | NONE => lookOn ()
      val () = read ()

      (* A term is in use from the declaration before which it was given to the
         last that uses it. *)
      val () = DynArray.app (fn n => bump (changes, n + 1, ~1)) last
      val (mostAlive, mostAt, _) =
        DynArray.foldli
          (fn (i, change, (most, at, alive)) =>
             let val alive = alive + change
             in if alive > most then (alive, i, alive) else (most, at, alive)
             end)
          (0, 0, 0) changes

      val {names = nameCount, levels = levelCount, terms = termCount} = LeanExport.counts export
      val int = Int.toString
      val sci = Real.fmt (StringCvt.SCI (SOME 3))
      val whole = Real.fmt (StringCvt.FIX (SOME 0))
      fun named print r = print (#1 (!r)) ^ " " ^ #2 (!r)
      fun classes (word, a) =
        List.mapPartial (fn (i, n) => if n = 0 then NONE else SOME (word i, int n))
          (rev (DynArray.foldli (fn (i, n, rest) => (i, n) :: rest) [] a))
    in
      map (fn (k, v) => k ^ " " ^ v)
        ([("names", int nameCount), ("levels", int levelCount), ("expressions", int termCount),
          ("declarations", int (!now)), ("axioms", int (!axioms)), ("definitions", int (!definitions)),
          ("theorems", int (!theorems)), ("opaques", int (!opaques)), ("quotients", int (!quotients)),
          ("inductive-blocks", int (!blocks)), ("mutual-blocks", int (!mutual)), ("nested-blocks", int (!nested)),
          ("constructors", int (!constructorCount)), ("recursors", int (!recursorCount)),
          ("rules", int (!ruleCount))]
         @ map (fn (k, n) => (TermKind.toString k ^ "-expressions", int (!n))) ofKind
         @ [("expressions-before-theorems", int (!beforeTheorems)),
            ("expressions-needed-later", int (DynArray.foldl (fn (b, n) => if b then n + 1 else n) 0 needed)),
            ("most-in-use", int mostAlive ^ " " ^ int mostAt),
            ("most-new", named whole newest),
            ("tree-size", sci (!total)),
            ("largest-tree", named sci widest),
            ("deepest-binders", named whole deepest),
            ("largest-variable", int (!largestIndex)),
            ("largest-level", int (!largestLevel)),
            ("largest-natural-bits", int (!largestNatural))]
         @ classes (fn i => "naturals-from-" ^ int (32 * i) ^ "-bits", naturals)
         @ classes (fn i => "declarations-with-new-below-2^" ^ int i, fresh))
    end
end
