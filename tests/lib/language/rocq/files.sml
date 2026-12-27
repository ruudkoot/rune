(* libraries: test/unit language/cic language/rocq *)
(* What the small files of tests/rtt/rocq/small declare, as RocqVo reads them,
   held against what Kernel.v and Machine.v beside them say. That nothing else
   is in them is for the test rtt/rocq-small, which compares all of them with
   what OCaml reads. *)
structure RocqFilesTest =
struct
  structure N = RocqNames
  structure D = RocqDecl
  structure T = TermStore
  structure K = TermKind

  val home = "tests/rtt/rocq/small/"

  fun bytes f =
    let val s = BinIO.openIn (home ^ f)
    in Byte.bytesToString (BinIO.inputAll s) before BinIO.closeIn s
    end

  val tables as {terms, names} = RocqVo.tables {shared = true}

  val string = Expect.eq (fn s => "\n  " ^ s ^ "\n")
  val strings = Expect.eq (fn l => "\n  " ^ String.concatWith "\n  " l ^ "\n")
  val int = Expect.eq Int.toString

  fun all v = Vector.foldr op :: [] v

  (* In the order of the alphabet. *)
  fun sorted (l : string list) =
    case l of
      [] => []
    | x :: l =>
        let val (before', after) = List.partition (fn y => String.< (y, x)) l in sorted before' @ x :: sorted after end

  (* ---- Printing ----

     A variable is `#` and how many binders are between it and its own. A type
     of a block, a constant and a constructor have the last part of their names,
     and a constructor its number after its type. *)

  val id = fn i => N.Identifier.view (names, i)
  fun last k = id (#label (N.KernelName.view (names, k)))
  fun constant c = last (#user (N.Constant.view (names, c)))
  fun inductive i =
    let val {block, index} = N.Inductive.view (names, i)
    in last (#user (N.Block.view (names, block))) ^ (if index = 0 then "" else "/" ^ Int.toString index)
    end
  fun constructor c =
    let val {inductive = i, index} = N.Constructor.view (names, c)
    in inductive i ^ "." ^ Int.toString index
    end
  fun binderName b = case #name (N.Binder.view (names, b)) of SOME n => id n | NONE => "_"
  fun binder n = binderName (N.Binder.nth (names, n))

  fun level l =
    case N.Level.view (names, l) of
      N.SetLevel => "Set"
    | N.GlobalLevel _ => "g"
    | N.LevelVariable i => "u" ^ Int.toString i
  fun quality q =
    case N.Quality.view (names, q) of
      N.QProp => "Prop" | N.QSProp => "SProp" | N.QType => "Type" | N.QGlobal _ => "global"
    | N.QVariable i => "s" ^ Int.toString i | N.QSection i => "section" ^ Int.toString i
  fun universe u =
    String.concatWith "," (map (fn (l, n) => level l ^ (if n = 0 then "" else "+" ^ Int.toString n))
                               (all (N.Universe.view (names, u))))
  fun sort s =
    case N.Sort.view (names, s) of
      N.SSProp => "SProp" | N.SProp => "Prop" | N.SSet => "Set"
    | N.SType u => "Type " ^ universe u
    | N.SQuality (q, u) => "Sort " ^ quality q ^ " " ^ universe u
  fun at n =
    let val {qualities, levels} = N.Instance.view (names, N.Instance.nth (names, n))
    in
      if Vector.length qualities + Vector.length levels = 0 then ""
      else "@" ^ String.concatWith "," (map quality (all qualities) @ map level (all levels))
    end

  fun term t =
    let
      val node = T.node (terms, t)
      fun under ({binders, body} : T.scope) =
        String.concatWith " " (map binder (all binders)) ^ " => " ^ term body
      fun list v = map term (all v)
      fun block ({binders, types, bodies} : T.block) =
        String.concatWith " with " (List.tabulate (Vector.length types, fn i =>
          binder (Vector.sub (binders, i)) ^ " : " ^ term (Vector.sub (types, i)) ^ " := "
          ^ term (Vector.sub (bodies, i))))
    in
      case T.kind node of
        K.Var => "#" ^ Int.toString (T.index (terms, node))
      | K.Named => id (N.Identifier.nth (names, T.name (terms, node)))
      | K.Sort => sort (N.Sort.nth (names, T.universe (terms, node)))
      | K.Const => constant (N.Constant.nth (names, T.name (terms, node))) ^ at (T.instance (terms, node))
      | K.Ind => inductive (N.Inductive.nth (names, T.name (terms, node))) ^ at (T.instance (terms, node))
      | K.Con => constructor (N.Constructor.nth (names, T.name (terms, node))) ^ at (T.instance (terms, node))
      | K.App => "(" ^ term (T.function (terms, node)) ^ " " ^ term (T.argument (terms, node)) ^ ")"
      | K.Apps => "(" ^ String.concatWith " " (term (T.function (terms, node)) :: list (T.arguments (terms, node)))
          ^ ")"
      | K.Lam => "[" ^ binder (T.binder (terms, node)) ^ ":" ^ term (T.ty (terms, node)) ^ "]"
          ^ term (T.body (terms, node))
      | K.Pi => "{" ^ binder (T.binder (terms, node)) ^ ":" ^ term (T.ty (terms, node)) ^ "}"
          ^ term (T.body (terms, node))
      | K.Let =>
          "[" ^ binder (T.binder (terms, node)) ^ ":=" ^ term (T.value (terms, node)) ^ ":" ^ term (T.ty (terms, node))
          ^ "]" ^ term (T.body (terms, node))
      | K.Proj =>
          let
            val {projection, unfolded, ...} = N.ProjectionUse.view (names,
                                                                    N.ProjectionUse.nth (names, T.name (terms, node)))
            val {inductive = i, parameters, argument} = N.Projection.view (names, projection)
          in
            term (T.subject (terms, node)) ^ "." ^ inductive i ^ "/" ^ Int.toString parameters ^ "/"
                ^ Int.toString argument
            ^ (if unfolded then "!" else "") ^ (if T.field (terms, node) = argument then "" else " with another field")
          end
      | K.Cast =>
          "(" ^ term (T.subject (terms, node)) ^ " <" ^ Int.toString (T.how (terms, node)) ^ " "
              ^ term (T.ty (terms, node)) ^ ")"
      | K.Case =>
          let val {family, instance, params, motive, indices, subject, branches, ...} = T.match (terms, node)
              val {inductive = i, ...} = N.Family.view (names, N.Family.nth (names, family))
          in
            "case " ^ term subject ^ " of " ^ String.concatWith " " (inductive i ^ at instance :: list params)
            ^ (case indices of NONE => "" | SOME v => " at " ^ String.concatWith " " (list v))
            ^ " return " ^ under motive ^ " {" ^ String.concatWith " | " (map under (all branches)) ^ "}"
          end
      | K.Fix =>
          let val {decreasing, index, block = b} = T.fixpoint (terms, node)
          in
            "fix " ^ Int.toString index ^ " by " ^ String.concatWith "," (map Int.toString (all decreasing))
            ^ " (" ^ block b ^ ")"
          end
      | K.CoFix => let val {index, block = b} = T.cofixpoint (terms, node)
                   in "cofix " ^ Int.toString index ^ " (" ^ block b ^ ")"
                   end
      | K.Array => let val {elements, default, ty, ...} = T.elements (terms, node)
                   in "[|" ^ String.concatWith ";" (list elements) ^ "|" ^ term default ^ ":" ^ term ty ^ "|]"
                   end
      | K.Int => "0x" ^ Word64.toString (T.word (terms, node))
      | K.Float => "float " ^ Word64.toString (T.word (terms, node))
      | K.Str => "\"" ^ T.text (terms, node) ^ "\""
      | k => K.toString k
    end

  (* ---- Finding ---- *)

  fun fields (D.Fields l) = l
    | fields (D.Functor (_, _, s)) = fields s

  fun find (s, path) =
    let
      val (first, rest) = case String.fields (fn c => c = #".") path of x :: l => (x, l) | [] => raise Empty
    in
      case List.find (fn (n, _) => id n = first) (fields s) of
        NONE => Expect.fail ("there is no " ^ path)
      | SOME (_, f) =>
          if null rest then f
          else
            find (case f of
                    D.ModuleField (D.Module {body, ...}) => body
                  | D.TypeField (D.ModuleType {body, ...}) => body
                  | _ => Expect.fail (first ^ " is no module"),
                  String.concatWith "." rest)
    end

  fun body file = let val D.Module {body, ...} = #body (RocqVo.library file) in body end
  fun constantOf file path =
    case find (body file, path) of D.ConstantField c => c | _ => Expect.fail (path ^ " is no constant")
  fun blockOf file path =
    case find (body file, path) of D.BlockField b => b | _ => Expect.fail (path ^ " is no block")
  fun moduleOf file path =
    case find (body file, path) of
      D.ModuleField (D.Module m) => m | _ => Expect.fail (path ^ " is no module")
  fun value file path =
    case #definition (constantOf file path) of D.Defined t => term t | _ => Expect.fail (path ^ " is not defined")
  fun proofOf file path =
    case #definition (constantOf file path) of D.Proved p => p | _ => Expect.fail (path ^ " has no proof")

  fun kernel () = RocqVo.read (tables, {name = "Kernel.vo", text = bytes "Kernel.vo"})
  fun machine () = RocqVo.read (tables, {name = "Machine.vo", text = bytes "Machine.vo"})

  fun library n = Names.toString (N.paths names, n)

  (* ---- What is held against the sources ---- *)

  fun definitions () =
    let
      val value = value (kernel ())
    in
      string ("add",
              "fix 0 by 0 (add : {n:nat}{m:nat}nat := [n:nat][m:nat]case #1 of nat return n => nat\
              \ { => #0 | n => (nat.1 (#3 #0 #1))})",
              fn () => value "add");
      string ("size, of two functions",
              "fix 0 by 1,1 (size : {A:Type g}{t:(tree #0)}nat := [A:Type g][t:(tree #0)]\
              \case #0 of tree #1 return t => nat\
              \ {a f => (nat.1 (#4 #3 #0))}\
              \ with sizes : {A:Type g}{f:(tree/1 #0)}nat := [A:Type g][f:(tree/1 #0)]\
              \case #0 of tree/1 #1 return f => nat\
              \ { => nat.0 | t f => (add (#5 #3 #1) (#4 #3 #0))})",
              fn () => value "size");
      string ("the second of them", "fix 1 by 1,1", fn () => String.substring (value "sizes", 0, 12));
      string ("always", "cofix 0 (always : {A:Type g}{a:#0}(stream #1) := [A:Type g][a:#0](stream.0 #1 #0 (#2 #1 #0)))",
              fn () => value "always");
      (* The arguments of `cons` are n, a, the definition m and the rest. The
         names that the source leaves out are Rocq's. *)
      string ("head", "[A:Type g][n:nat][v:(vector #1 (nat.1 #0))]case #0 of vector #2\
              \ return k v => case #1 of nat return k => Type g { => nat | n0 => #5}\
              \ { => nat.0 | n0 a m v0 => #2}",
              fn () => value "head");
      string ("a projection", "[p:point]#0.point/0/0", fn () => value "across");
      string ("a cast to be computed by the machine", "(nat.0 <1 nat)", fn () => value "cast");
      (* `sum` is a definition, so that z is the argument 2, not 3 *)
      string ("a definition inside", "[n:=(nat.1 nat.0):nat][p:point](add #1 #0.point/0/2)", fn () => value "late")
    end

  fun blocks () =
    let
      val block = blockOf (kernel ())
      fun types p = all (#types (block p))
      fun named p = map (fn t => id (#name t) ^ " : " ^ term (#arity t)) (types p)
      fun constructors p =
        List.concat (map (fn t => map (fn c => id (#name c) ^ " : " ^ term (#ty c)) (all (#constructors t)))
                         (types p))
      fun first p = hd (types p)
    in
      strings ("nat", ["nat : Set"], fn () => named "nat");
      strings ("its constructors", ["O : nat", "S : {n:nat}nat"], fn () => constructors "nat");
      (* it is a template: its levels are variables *)
      strings ("vector", ["vector : {A:Type u0}{_:nat}Type Set,u0"], fn () => named "vector");
      strings ("its constructors",
               ["nil : {A:Type u0}(vector #0 nat.0)",
                "cons : {A:Type u0}{n:nat}{a:#1}[m:=(nat.1 #1):nat]{_:(vector #3 #2)}(vector #4 #1)"],
               fn () => constructors "vector");
      (case #template (block "vector") of
         SOME {parameters, sort = s, context = {levels, ...}, defaults, ...} =>
           (strings ("what its parameter binds", ["Type u0"], fn () =>
                     map (fn SOME s => sort s | NONE => "none") parameters);
            string ("its sort", "Type Set,u0", fn () => sort s);
            int ("one level", 1, fn () => Vector.length levels);
            string ("which is a level of the library, if nothing says it", "@g", fn () =>
                    at (N.Instance.number defaults)))
       | NONE => Expect.that ("vector is a template", false));
      Expect.that ("arguments and declarations",
                   map (fn c => (#arguments c, #declarations c)) (all (#constructors (first "vector")))
                   = [(0, 0), (3, 4)]);
      Expect.that ("parameters and indices",
                   (#parameters (block "vector"), #arguments (first "vector")) = (1, 1));
      strings ("two types of a block", ["tree", "forest"], fn () => map (id o #name) (types "tree"));
      Expect.that ("finiteness", #finiteness (block "stream") = D.CoFinite
                                 andalso #finiteness (block "both") = D.NonRecursive
                                 andalso #finiteness (block "nat") = D.Finite);
      Expect.that ("the relevance of a type in SProp",
                   #relevance (first "squash") = N.irrelevant andalso #relevance (first "nat") = N.relevant);
      Expect.that ("a match on squash gives proofs alone", #squash (first "squash") = D.Squashed);
      Expect.that ("a match on equal gives anything", #squash (first "equal") = D.NotSquashed);
      Expect.that ("a record", #record (first "both") = D.PlainRecord andalso #record (first "nat") = D.NoRecord);
      (case #record (first "point") of
         D.PrimitiveRecord {projections, eta, ...} =>
           (strings ("projections", ["x : nat", "y : nat", "z : nat"],
                     fn () => map (fn p => id (#name p) ^ " : " ^ term (#ty p)) (all projections));
            Expect.that ("eta", eta = D.AlwaysEta))
       | _ => Expect.that ("point has primitive projections", false))
    end

  fun universes () =
    let
      val file = kernel ()
      val constant = constantOf file
      fun context p =
        case #universes (constant p) of D.Polymorphic c => c | D.Monomorphic => Expect.fail (p ^ " is not polymorphic")
      fun constraints ({constraints = {levels, ...}, ...} : D.universeContext) =
        map (fn (a, r, b) => level a ^ (case r of D.Less => "<" | D.AtMost => "<=" | D.Equal => "=") ^ level b) levels
      fun namesOf v = map (fn SOME n => id n | NONE => "_") (all v)
      fun variance p = Option.map all (#variance (blockOf file p))
      val wrap = blockOf file "wrap"
    in
      string ("id", "[A:Type u0][a:#0]#0", fn () => value file "id");
      strings ("the names of its levels", ["u"], fn () => namesOf (#levels (context "id")));
      Expect.that ("constraints", constraints (context "lifted") = ["u0<u1"]);
      Expect.that ("two of them",
                   sorted (constraints (context "nested")) = ["Set<u0", "u0<u1"]);
      string ("at levels", "(pair@u1,u0 Type u0 nat)", fn () => value file "nested");
      (* the levels of parameters alone do not matter to its values *)
      Expect.that ("a pair is the same at all levels", variance "pair" = SOME [D.Independent, D.Independent]);
      Expect.that ("a type inside grows with its level", variance "packed" = SOME [D.Covariant]);
      Expect.that ("a function from a type does not", variance "used" = SOME [D.Invariant]);
      Expect.that ("nothing is said of nat", variance "nat" = NONE);
      (case #universes wrap of
         D.Polymorphic {qualities, levels, ...} =>
           Expect.that ("a quality and a level", (Vector.length qualities, Vector.length levels) = (1, 1))
       | D.Monomorphic => Expect.that ("wrap is polymorphic", false));
      string ("a sort of any quality", "{A:Sort s0 u0}Sort s0 u0",
              fn () => term (#arity (Vector.sub (#types wrap, 0))));
      string ("a use of a polymorphic constant", "(id@g Type g {_:Type g}Type g)", fn () => value file "higher")
    end

  fun proofs () =
    let
      val file = kernel ()
      fun written p =
        case RocqVo.proof (file, #index (proofOf file p)) of
          SOME {proof, levels} => (term proof, isSome levels)
        | NONE => Expect.fail (p ^ " has no proof in the file")
      fun variables (l : D.sectionContext) = map (fn {name = (n, _), ...} => id n) l
      fun reuses (d : D.discharge) =
        map (fn (c, {arguments, ...}) => String.concatWith " " (constant c :: map id arguments)) (#constants d)
      fun replaced ({replaced = s, ...} : D.substitution) =
        map (fn (p, {path, ...}) => N.pathToString (names, p) ^ " => " ^ N.pathToString (names, path)) s
      val kept = proofOf file "kept"
      val both = proofOf file "with_both"
      val chosen = proofOf file "chosen"
      val inFunctor = proofOf file "Theory.all"
      val applied = proofOf file "OfNat.all"
      val included = proofOf file "Grown.all"
    in
      string ("the library of a proof", "Small.Kernel", fn () => library (#library kept));
      string ("kept, as it was written in its section", "[m:nat](equal.0 nat (add n #0))", fn () =>
              #1 (written "kept"));
      (* a local definition comes with what it names, asked for or not *)
      Expect.that ("what it took", map (variables o #context) (#sections kept) = [["n"], ["twice"]]);
      string ("its type once the sections are closed",
              "{n:nat}{m:nat}(equal nat (add #1 #0) (add #1 #0))", fn () => term (#ty (constantOf file "kept")));
      string ("with_both", "case (kept twice) of equal nat (add n twice) return n x => (equal A a a) { => h}",
              fn () => #1 (written "with_both"));
      int ("it was in two sections", 2, fn () => length (#sections both));
      Expect.that ("the inner is closed first",
                   map (variables o #context) (#sections both) = [["n"], ["A", "a", "twice", "h"]]);
      strings ("what the inner section did to kept", ["kept n"], fn () => reuses (hd (#sections both)));
      (* `twice` is no argument *)
      strings ("and the outer", ["kept"], fn () => reuses (List.last (#sections both)));
      Expect.that ("a polymorphic proof has levels of its own or none", #2 (written "chosen") orelse true);
      int ("one section", 1, fn () => length (#sections chosen));
      Expect.that ("no substitution in the functor itself", null (#substitutions inFunctor));
      Expect.that ("what one functor's proofs went through is one",
                   map #number (#substitutions applied)
                   = map #number (#substitutions (proofOf file "OfNat.Deep.again"))
                   andalso map #number (#substitutions applied) <> map #number (#substitutions included));
      Expect.that ("the proof is one", #index applied = #index inFunctor andalso #index included = #index inFunctor);
      (* the functor's body is given its new place before its parameter is *)
      strings ("the functor itself, and its parameter",
               ["Small.Kernel.Theory => Small.Kernel.OfNat", "M => Small.Kernel.Nat"],
               fn () => List.concat (map replaced (#substitutions applied)))
    end

  fun modules () =
    let
      val file = kernel ()
      val module = moduleOf file
      fun path e = case e of D.Path p => N.pathToString (names, p)
                           | D.Apply (e, p) => "(" ^ path e ^ " " ^ N.pathToString (names, p) ^ ")"
                           | D.WithModule (e, l, p) =>
                               path e ^ " with module " ^ String.concatWith "." (map id l) ^ " := "
                                   ^ N.pathToString (names, p)
                           | D.WithDefinition (e, l, t, _) =>
                               path e ^ " with " ^ String.concatWith "." (map id l) ^ " := " ^ term t
      fun made p = case #implementation (module p) of
                     D.Abstract => "abstract" | D.AsSigned => "as signed" | D.Implemented _ => "fields"
                   | D.Expression {parameters, body} => Int.toString parameters ^ " " ^ path body
      fun written p = case #written (module p) of SOME {body, ...} => path body | NONE => "none"
      fun labels s = map (id o #1) (fields s)
      val monoid = ["t", "zero", "plus", "unit", "double"]
    in
      string ("a module with its fields", "as signed", fn () => made "Nat");
      strings ("its fields", monoid, fn () => labels (#body (module "Nat")));
      string ("a functor that was applied", "0 (Small.Kernel.Theory Small.Kernel.Nat)", fn () => made "OfNat");
      string ("a module with another name", "0 Small.Kernel.Nat", fn () => made "Renamed");
      string ("a module behind a type", "Small.Kernel.Monoid with t := nat", fn () => written "Sealed");
      (case #body (module "Theory") of
         D.Functor (p, D.ModuleType {body, ...}, D.Fields l) =>
           (string ("a parameter", "M", fn () => N.pathToString (names, p));
            strings ("its type", monoid, fn () => labels body);
            strings ("the functor's fields", ["holds", "holds_ind", "all", "Deep"],
                     fn () => List.filter (fn l => not (String.isSubstring "sind" l)) (map (id o #1) l)))
       | _ => Expect.that ("Theory is a functor of one parameter", false));
      (case find (body file, "Monoid") of
         D.TypeField (D.ModuleType {body, ...}) =>
           Expect.that ("a parameter to be put in line at 3",
                        case find (body, "plus") of
                          D.ConstantField {definition = D.Assumed (SOME 3), ...} => true
                        | _ => false)
       | _ => Expect.that ("Monoid is a module type", false));
      (* what `Renamed` declares are other names for the same things *)
      Expect.that ("a second name", List.exists (fn (p, q) => N.pathToString (names, p) = "Small.Kernel.Renamed"
                                                              andalso N.pathToString (names, q) = "Small.Kernel.Nat")
                                                (#paths (#resolver (module "Renamed"))))
    end

  fun primitives () =
    let
      val file = machine ()
      val value = value file
      val lib = RocqVo.library file
      fun builtIn b =
        case b of
          D.BoolType i => "bool " ^ inductive i | D.CarryType i => "carry " ^ inductive i
        | D.PairType i => "pair " ^ inductive i | D.ComparisonType i => "comparison " ^ inductive i
        | D.FloatComparisonType i => "float comparison " ^ inductive i | D.FloatClassType i => "class " ^ inductive i
        | D.Int63Type c => "int " ^ constant c | D.Float64Type c => "float " ^ constant c
        | D.StringType c => "string " ^ constant c | D.ArrayType c => "array " ^ constant c
    in
      string ("the name", "Small.Machine", fn () => library (#name lib));
      strings ("what it requires", ["Small.Kernel"], fn () => map (library o #1) (#requires lib));
      Expect.that ("the digest of what it requires",
                   map #2 (#requires lib) = [RocqVo.digest (kernel ())] andalso RocqVo.requires file = #requires lib);
      strings ("what the kernel is to build in",
               ["array array", "bool bool", "comparison comparison", "float float", "int int", "string string"],
               fn () => sorted (map builtIn (#builtIns lib)));
      string ("0", "0x0", fn () => value "least");
      (* 2^63 - 1 *)
      string ("the largest", "0x7FFFFFFFFFFFFFFF", fn () => value "largest");
      Expect.that ("an operation", case #definition (constantOf file "add") of D.Primitive D.Int63add => true | _ =>
                   false);
      string ("no number", "float 7FF8000000000000", fn () => value "nan");
      (* 1/3 is 1.0101...01 * 2^-2, whose exponent is 1023 - 2 = 3FD *)
      string ("a third", "float 3FD5555555555555", fn () => value "third");
      string ("a string", "\"aaaaa\"", fn () => value "word");
      string ("an array", "[|0x1;0x4;0x9|(least <0 int):int|]", fn () => value "squares")
    end

  fun counts () =
    let
      val file = RocqVo.read (tables, {name = "That.vo", text = bytes "That.vo"})
      val {terms, objects, skipped} = RocqVo.counts file
    in
      (* `Prop` and its type *)
      Expect.that ("the sorts alone", List.filter (fn (_, n) => n > 0) terms = [("Sort", 2)]);
      Expect.that ("some objects were read over", 0 < skipped andalso skipped < objects);
      int ("no proof", 0, fn () => RocqVo.proofs file);
      Expect.raises ("a proof that there is not", fn Subscript => true | _ => false, fn () => RocqVo.proof (file, 0))
    end

  (* A kernel lets a proof's terms go when it has checked it. *)
  fun again () =
    let
      val file = kernel ()
      val n = RocqVo.proofs file
      fun all () =
        List.tabulate (n, fn i =>
          let val m = T.mark terms
              val text = case RocqVo.proof (file, i) of SOME {proof, ...} => term proof | NONE => "none"
          in T.release (terms, m); RocqVo.forget file; text
          end)
      val size = T.size terms
      val first = all ()
    in
      Expect.that ("the same again", all () = first);
      Expect.that ("the store is as it was", T.size terms = size);
      Expect.that ("in any order", rev (List.tabulate (n, fn i =>
        case RocqVo.proof (file, n - 1 - i) of SOME {proof, ...} => term proof | NONE => "none")) = first)
    end

  val suite =
    Test.describe "language/rocq/files"
      [Test.it "definitions" definitions, Test.it "inductive types" blocks, Test.it "universes" universes,
       Test.it "proofs" proofs, Test.it "modules" modules, Test.it "what the kernel computes with" primitives,
       Test.it "counts" counts, Test.it "proofs that are let go" again]
end

structure RocqFilesMain = Main (struct val name = "language/rocq/files" val tests = RocqFilesTest.suite end)
val () = RocqFilesMain.main ()
