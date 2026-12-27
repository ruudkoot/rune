(* What compiled libraries of Rocq hold: a line for each question, a word for
   the question and then the number. The lines and their order are the same for
   every file. `rtt check --read-only` prints them, and docs/rtt.md says what
   each is. *)
structure RocqCensus =
struct
  structure D = RocqDecl

  (* The questions about declarations, in the order of their lines. *)
  datatype question =
      Libraries
    | Assumptions | Definitions | OpaqueConstants | Primitives
    | Blocks | MutualBlocks | CoBlocks | TemplateBlocks | Types | Constructors | PrimitiveRecords
    | Polymorphic | Unguarded | NotPositive | AnyUniverses
    | Modules | Functors | ModuleTypes
    | Levels | Constraints | Qualities
    | Proofs | MissingProofs

  val questions =
    [(Libraries, "libraries"), (Assumptions, "assumptions"), (Definitions, "definitions"),
     (OpaqueConstants, "opaque-constants"), (Primitives, "primitives"), (Blocks, "inductive-blocks"),
     (MutualBlocks, "mutual-blocks"), (CoBlocks, "coinductive-blocks"), (TemplateBlocks, "template-blocks"),
     (Types, "types"), (Constructors, "constructors"), (PrimitiveRecords, "primitive-records"),
     (Polymorphic, "polymorphic-declarations"), (Unguarded, "without-guard-check"),
     (NotPositive, "without-positivity-check"), (AnyUniverses, "without-universe-check"),
     (Modules, "modules"), (Functors, "functors"), (ModuleTypes, "module-types"), (Levels, "levels"),
     (Constraints, "level-constraints"), (Qualities, "qualities"), (Proofs, "proofs"),
     (MissingProofs, "missing-proofs")]

  (* The libraries that `options` says, each with all its proofs. *)
  fun lines options =
    let
      val answers = map (fn (q, _) => (q, ref 0)) questions
      fun add (q, n) = let val r = #2 (valOf (List.find (fn (p, _) => p = q) answers)) in r := !r + n end
      fun one q = add (q, 1)

      fun flags ({guarded, positive, universes, ...} : D.flags) =
        (if guarded then () else one Unguarded;
         if positive then () else one NotPositive;
         if universes then () else one AnyUniverses)
      fun universes D.Monomorphic = ()
        | universes (D.Polymorphic _) = one Polymorphic

      fun constant (c : D.constant) =
        (one (case #definition c of
                D.Assumed _ => Assumptions
              | D.Defined _ => Definitions
              | D.Proved _ => OpaqueConstants
              | D.Primitive _ => Primitives);
         universes (#universes c); flags (#flags c))

      fun block (b : D.block) =
        (one Blocks;
         if Vector.length (#types b) > 1 then one MutualBlocks else ();
         if #finiteness b = D.CoFinite then one CoBlocks else ();
         if isSome (#template b) then one TemplateBlocks else ();
         add (Types, Vector.length (#types b));
         Vector.app (fn t : D.inductive =>
                       (add (Constructors, Vector.length (#constructors t));
                        case #record t of D.PrimitiveRecord _ => one PrimitiveRecords | _ => ()))
                    (#types b);
         universes (#universes b); flags (#flags b))

      (* The fields that a module has beside its signature are the same
         declarations, seen from inside, and are not counted again. *)
      fun field f =
        case f of
          D.ConstantField c => constant c
        | D.BlockField b => block b
        | D.ModuleField m => (one Modules; module m)
        | D.TypeField (D.ModuleType {body, ...}) => (one ModuleTypes; functor' body; signature' body)
      and module (D.Module {body, ...}) = (functor' body; signature' body)
      and functor' (D.Functor _) = one Functors
        | functor' (D.Fields _) = ()
      and signature' (D.Fields l) = app (field o #2) l
        | signature' (D.Functor (_, _, s)) = signature' s

      val terms = ref []
      val objects = ref 0
      val skipped = ref 0

      fun each (tables, file) =
        let
          val {body = D.Module {body, ...}, levels, qualities, ...} = RocqVo.library file
          val () = one Libraries
          val () = signature' body
          val () = add (Levels, length (#levels levels))
          val () = add (Constraints, length (#constraints levels))
          val () = add (Qualities, length qualities)
          val () =
            CheckRocq.proofs (tables, file)
              (fn NONE => one MissingProofs
                | SOME {levels, ...} =>
                    (one Proofs;
                     case levels of
                       NONE => ()
                     | SOME l => (add (Levels, length (#levels l)); add (Constraints, length (#constraints l)))))
          val counts = RocqVo.counts file
        in
          terms := (if null (!terms) then #terms counts
                    else ListPair.mapEq (fn ((c, n), (_, m)) => (c, n + m)) (!terms, #terms counts));
          objects := !objects + #objects counts;
          skipped := !skipped + #skipped counts
        end

      val files = CheckRocq.visit options each
      fun line (word, n) = word ^ " " ^ Int.toString n
    in
      (files,
       ListPair.map (fn ((_, word), (_, n)) => line (word, !n)) (questions, answers)
       @ [line ("terms", foldl (fn ((_, n), sum) => n + sum) 0 (!terms))]
       @ map (fn (c, n) => line (String.map Char.toLower c ^ "-terms", n)) (!terms)
       @ [line ("objects", !objects), line ("objects-read-over", !skipped)])
    end
end
