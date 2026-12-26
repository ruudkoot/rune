(* The shapes of what a compiled file holds, for `OCamlMarshal`. They say, one
   type of Rocq's kernel after another, what checker/values.ml says to rocqchk;
   where a type of OCaml's has names for its constructors, a comment gives them
   in their order, since a file holds their numbers alone.

   Rewrite rules have their whole shape here, though no kernel is given them:
   a file is refused when a byte of it is wrong, and declined when a rule of it
   is right. *)
structure RocqShapes =
struct
  open OCamlMarshal

  val bool = Enum 2

  (* A node of a balanced tree has the tree of what is before it, what it
     holds, the tree of what is after it, and its height. *)
  fun set (x, element) = (x, Sum (1, [[Named x, element, Named x, Int]]))
  fun map (x, key, data) = (x, Sum (1, [[Named x, key, data, Named x, Int]]))

  (* The same by hash first: a map from the hash to the few that have it. *)
  fun hashedSet (x, element) = [set (x ^ " of one hash", element), map (x, Int, Named (x ^ " of one hash"))]
  fun hashedMap (x, key, data) =
    [map (x ^ " of one hash", key, data), map (x, Int, Named (x ^ " of one hash"))]

  val table =
    [(* ---- Names ----

        A path lists its innermost identifier first. A constant and a mutual
        block have a name as the user sees it and, where that is another, the
        one of what they stand for. *)
     ("identifier", String),
     ("path", List (Named "identifier")),
     ("name", Sum (1, [[Named "identifier"]])),  (* anonymous; named *)
     ("bound module", Tuple [Int, String, Named "path"]),
     ("module path",
      Sum (0, [[Named "path"], [Named "bound module"], [Named "module path", Named "identifier"]])),
     ("kernel name", Tuple [Named "module path", Named "identifier", Int]),
     ("global name", Sum (0, [[Named "kernel name"], [Named "kernel name", Named "kernel name"]])),
     ("inductive type", Tuple [Named "global name", Int]),
     ("constructor of a type", Tuple [Named "inductive type", Int]),
     (* the type, how many parameters, which argument *)
     ("primitive projection", Tuple [Named "inductive type", Int, Int]),

     (* ---- Universes and qualities ---- *)
     ("global level", Tuple [Named "path", String, Int]),
     ("level itself", Sum (1, [[Named "global level"], [Int]])),  (* Set; global; variable *)
     ("level", Tuple [Int, Named "level itself"]),
     ("universe", List (Tuple [Named "level", Int])),
     ("global quality", Tuple [Named "path", Int]),
     (* bound; of a section; to be unified, which no file should have *)
     ("quality variable", Sum (0, [[Int], [Int], [String, Int]])),
     ("constant quality", Enum 3),  (* Prop, SProp, Type *)
     ("quality",
      Sum (0, [[Named "quality variable"], [Named "constant quality"], [Named "global quality"]])),
     set ("elimination constraints", Tuple [Named "quality", Enum 2, Named "quality"]),
     set ("universe constraints", Tuple [Named "level", Enum 3, Named "level"]),
     ("constraints", Tuple [Named "elimination constraints", Named "universe constraints"]),
     ("instance", Tuple [Array (Named "quality"), Array (Named "level")]),
     ("universe context",
      Tuple [Tuple [Array (Named "name"), Array (Named "name")], Named "constraints"])]
    @ hashedSet ("levels", Named "level")
    @ [("universe context set", Tuple [Named "levels", Named "universe constraints"]),

     (* ---- Terms ---- *)
     (* SProp, Prop, Set; Type, of a global quality, of a quality variable *)
     ("sort",
      Sum (3, [[Named "universe"], [Named "global quality", Named "universe"],
               [Named "quality variable", Named "universe"]])),
     ("relevance", Sum (2, [[Named "quality variable"]])),  (* relevant, irrelevant; variable *)
     ("binder", Tuple [Named "name", Named "relevance"]),
     ("binders", Array (Named "binder")),
     ("terms", Array (Named "term")),
     (* the type, how many parameters, of each constructor how many arguments
        with and without the local definitions, how to print *)
     ("case information", Tuple [Named "inductive type", Int, Array Int, Array Int, Tuple [Enum 5]]),
     ("projection", Tuple [Named "primitive projection", bool]),
     ("recursive definitions", Tuple [Named "binders", Named "terms", Named "terms"]),
     ("term",
      Sum (0,
        [[Int],                                                            (* Rel *)
         [Named "identifier"],                                             (* Var *)
         [Never "a metavariable"],                                         (* Meta *)
         [Never "an existential variable"],                                (* Evar *)
         [Named "sort"],                                                   (* Sort *)
         [Named "term", Enum 3, Named "term"],                             (* Cast *)
         [Named "binder", Named "term", Named "term"],                     (* Prod *)
         [Named "binder", Named "term", Named "term"],                     (* Lambda *)
         [Named "binder", Named "term", Named "term", Named "term"],       (* LetIn *)
         [Named "term", Named "terms"],                                    (* App *)
         [Tuple [Named "global name", Named "instance"]],                  (* Const *)
         [Tuple [Named "inductive type", Named "instance"]],               (* Ind *)
         [Tuple [Named "constructor of a type", Named "instance"]],        (* Construct *)
         [Named "case information", Named "instance", Named "terms",       (* Case *)
          Tuple [Tuple [Named "binders", Named "term"], Named "relevance"],
          Sum (1, [[Named "terms"]]), Named "term",
          Array (Tuple [Named "binders", Named "term"])],
         [Tuple [Tuple [Array Int, Int], Named "recursive definitions"]],  (* Fix *)
         [Tuple [Int, Named "recursive definitions"]],                     (* CoFix *)
         [Named "projection", Named "relevance", Named "term"],            (* Proj *)
         [Int],                                                            (* Int *)
         [Float],                                                          (* Float *)
         [String],                                                         (* String *)
         [Named "instance", Named "terms", Named "term", Named "term"]])),  (* Array *)
     (* an assumption; a definition, whose value is before its type *)
     ("context",
      List (Sum (0, [[Named "binder", Named "term"], [Named "binder", Named "term", Named "term"]]))),
     ("section context",
      let val variable = Tuple [Named "identifier", Named "relevance"]
      in List (Sum (0, [[variable, Named "term"], [variable, Named "term", Named "term"]]))
      end),

     (* ---- Substitutions of module paths ---- *)
     ("hint", Sum (0, [[Int, Option (Tuple [Named "term", Named "universe context"])], [Named "kernel name"]])),
     map ("paths by path", Named "module path", Named "module path")]
    @ hashedMap ("hints", Named "kernel name", Named "hint")
    @ [("resolver", Tuple [Named "module path", Named "paths by path", Named "hints"]),
     map ("substitution", Named "module path", Named "resolver"),

     (* ---- What the end of a section does to a proof ---- *)
     ("arguments of a section", Tuple [List (Named "identifier"), Named "instance"])]
    @ hashedMap ("uses of a section", Named "global name", Named "arguments of a section")
    @ [("discharge",
      Tuple [Tuple [Named "uses of a section", Named "uses of a section"],
             Tuple [Named "section context", Named "universe context", Named "instance"]]),
     ("proof", Sum (0, [[List (Named "substitution"), List (Named "discharge"), Named "path", Int]])),

     (* ---- Declarations ---- *)
     ("strategy", Sum (2, [[Int]])),  (* expand, opaque; a level *)
     map ("strategies of variables", Named "identifier", Named "strategy"),
     set ("identifiers", Named "identifier")]
    @ hashedMap ("strategies of constants", Named "global name", Named "strategy")
    @ hashedMap ("strategies of projections", Named "primitive projection", Named "strategy")
    @ [set ("constants", Named "global name"),
     set ("projections", Named "primitive projection"),
     (* the last three say what is transparent: of each kind those of the set, or
        all but those *)
     ("strategies",
      Tuple [Named "strategies of variables", Named "strategies of constants",
             Named "strategies of projections", Tuple [bool, Named "identifiers"],
             Tuple [bool, Named "constants"], Tuple [bool, Named "projections"]]),
     ("flags",
      Tuple [bool, bool, bool, bool, Named "strategies", bool, bool, bool, bool, bool, bool, bool, bool]),
     ("universes of a declaration", Sum (1, [[Named "universe context"]])),
     ("compiled code",
      Sum (2, [[Array bool, Tuple [Named "path", Int],
                Tuple [Array (Sum (0, [[Named "inductive type"], [Named "global name"], [Int]]))]],
               [Named "global name"]])),
     ("constant",
      Tuple [Enum 1, Named "instance",
             (* assumed; defined; proved; primitive; symbol of rewrite rules *)
             Sum (0, [[Option Int], [Named "term"], [Named "proof"], [Enum 63], [bool]]),
             Named "term", Named "relevance", Named "compiled code", Named "universes of a declaration",
             bool, Named "flags"]),
     ("automaton",
      Tuple [Int,
             Array (Tuple [Sum (1, [[Sum (0, [[Named "inductive type"], [Named "global name"]])]]),
                           Array (Array Int)])]),
     set ("qualities", Named "quality"),
     ("inductive body",
      Tuple [Named "identifier", Named "context", Named "sort", Named "term",
             (* none; a class or structure without projections; with them *)
             Sum (2, [[Named "identifier", Array (Named "identifier"), Array (Named "relevance"),
                       Named "terms", Enum 3]]),
             Array (Named "identifier"), Named "terms", Int, Int,
             Option (Sum (1, [[Named "qualities"]])),
             Array (Tuple [Named "context", Named "term"]), Array Int, Array Int,
             Named "automaton", Named "relevance", bool, Int, Int, Array (Tuple [Int, Int])]),
     ("mutual block",
      Tuple [Array (Named "inductive body"), Enum 3, Enum 1, Named "instance", Int, Int, Named "context",
             Named "universes of a declaration",
             Option (Tuple [List (Option (Named "sort")), Named "sort", Named "universe context",
                            Named "instance"]),
             Option (Array (Enum 3)), Option (Array (Enum 3)), Option bool, Named "flags"]),

     (* ---- Rewrite rules ---- *)
     ("instance pattern",
      Tuple [Array (Sum (0, [[Option Int], [Named "constant quality"], [Named "global quality"]])),
             Array (Option Int)]),
     ("head pattern",
      Sum (0,
        [[Int],
         [Sum (3, [[Option Int], [Named "global quality", Option Int], [Option Int, Option Int]])],
         [Named "global name", Named "instance pattern"],
         [Named "inductive type", Named "instance pattern"],
         [Named "constructor of a type", Named "instance pattern"],
         [Int], [Float], [String],
         [Array (Named "argument pattern"), Named "pattern"],
         [Array (Named "argument pattern"), Named "argument pattern"]])),
     ("elimination patterns",
      List (Sum (0,
        [[Array (Named "argument pattern")],
         [Named "inductive type", Named "argument pattern", Array (Named "argument pattern")],
         [Named "primitive projection"]]))),
     ("pattern", Tuple [Named "head pattern", Named "elimination patterns"]),
     ("argument pattern", Sum (1, [[Int], [Named "pattern"]])),
     ("rewrite rules",
      Tuple [List (Tuple [Named "global name",
                          Tuple [Tuple [Int, Int, Int],
                                 Tuple [Named "instance pattern", Named "elimination patterns"],
                                 Named "term"]])]),

     (* ---- Modules ---- *)
     (* a path; an application; `with` a module, or a definition *)
     ("module expression",
      Sum (0,
        [[Named "module path"],
         [Named "module expression", Named "module path"],
         [Named "module expression",
          Sum (0, [[List (Named "identifier"), Named "module path"],
                   [List (Named "identifier"), Tuple [Named "term", Option (Named "universe context")]]])]])),
     ("fields",
      List (Tuple [Named "identifier",
                   Sum (0, [[Named "constant"], [Named "mutual block"], [Named "rewrite rules"],
                            [Named "module"], [Named "module type"]])])),
     ("signature",
      Sum (0, [[Named "fields"], [Named "bound module", Named "module type", Named "signature"]])),
     ("functor expression", Sum (0, [[Named "module expression"], [Named "functor expression"]])),
     ("module",
      Tuple [(* abstract, as its signature; an expression; fields *)
             Sum (0, [[Sum (2, [[Named "functor expression"], [Named "resolver", Named "fields"]])]]),
             Named "signature", Option (Named "functor expression"), Named "resolver"]),
     ("module type",
      Tuple [Enum 1, Named "signature", Option (Named "functor expression"), Named "resolver"]),

     (* ---- The segments ---- *)
     (* the digest of a library, or with it that of its proofs *)
     ("required libraries", Array (Tuple [Named "path", Sum (0, [[String], [String, String]])])),
     set ("global qualities", Named "global quality"),
     ("library",
      Tuple [Tuple [Named "path", Named "module", Named "universe context set",
                    Tuple [Named "global qualities", Named "elimination constraints"],
                    Named "required libraries", Tuple [bool],
                    List (Sum (0, [[Enum 6, Named "inductive type"], [Enum 4, Named "global name"]]))],
             Skipped, Skipped]),
     ("summary", Tuple [Named "path", Named "required libraries", String, Skipped]),
     (* for each piece of code its bytes, its free variables, where it is to be
        patched, and what with *)
     ("machine library",
      Tuple [Named "path",
             Array (Tuple [String, Array (Sum (0, [[Named "identifier"], [Int]])), String,
                           Array (Sum (0,
                             [[Named "sort"], [Never "an existential variable"], [Int], [Named "instance"],
                              [Any], [Int], [Float], [String],
                              [Tuple [Array (Tuple [Int, Int]), bool, Int]], [Enum 12]]))])]),
     ("proofs",
      Array (Option (Tuple [Named "term", Sum (0, [[Enum 1], [Named "universe context set"]])])))]

  val shapes = OCamlMarshal.shapes table
end
