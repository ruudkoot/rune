(* The components of a tree and the tests of each
   (docs/plans/testing/testing-time.md, D2 and M3; docs/testing.md,
   Components): a map from the tree's paths, by glob, to the component
   that owns each, and the tests' tags `component:NAME`, by which a change
   selects the tests of what it touched.

   A map is a file of lines, each a glob, a tab and a component; a line
   that begins with # and an empty line say nothing. In a glob `*` matches
   any characters, / among them, and `?` one; a glob without either names
   one path. A path's component is that of the line whose glob matches it
   with the longest part before its first wildcard, so that `lib/json/*`
   outweighs `lib/*` and `docs/testing.md` outweighs `docs/*`. Two such
   lines of one length are a mistake, as is a tracked path that no line
   matches and a line that matches no tracked path.

   A path's users are the components whose build files reach it, as the
   plans of those build files say (`rune --plan`, docs/build.md, The
   plan): a plan lists it as a unit's source or a build file it reads, or
   lists the library it lies in, a directory under lib with a
   library.build.

   Area: Running tests *)
signature COMPONENTS =
sig
  (* A map of paths to components. *)
  type map

  (* `parse text` is the map of the lines of `text`.

     Raises: `Fail` with the line's number when a line is not a glob, a
     tab and a component.

     Example: `names (parse "lib/json/*\tjson\n# prose\ndocs/*\tdoc\n") = ["doc", "json"]` *)
  val parse : string -> map

  (* `read file` is the map in `file`.

     Raises: `Fail` when `file` cannot be read or a line is not a glob, a
     tab and a component. *)
  val read : string -> map

  (* `names m` is every component `m` names, each once, sorted. *)
  val names : map -> string list

  (* `owners (m, path)` is the component of `path` in `m`, or none, or
     two or more.

     None when no line of `m` matches it, and two or more when the lines
     that match it with the longest part before a wildcard are two or more.

     Example: `owners (parse "lib/*\tlib\nlib/json/*\tjson\n", "lib/json/json.sml") = ["json"]`

     Example: `owners (parse "lib/*\tlib\n", "docs/testing.md") = []` *)
  val owners : map * string -> string list

  (* `check (m, paths)` is what is wrong with `m` for the tracked paths
     `paths`.

     That is the paths no line matches, those that two lines match with
     parts before a wildcard of one length (and their globs), and the globs
     of the lines that match none of them. *)
  val check : map * string list -> {unmapped : string list, ambiguous : (string * string list) list, unused : string list}

  (* `ofTags tags` is the components the tags `tags` name, `component:NAME`
     each, each once in the order of its first tag.

     Example: `ofTags ["check", "component:rhc", "component:lang", "component:rhc"] = ["rhc", "lang"]` *)
  val ofTags : string list -> string list

  (* `tag names tree` is `tree` with a tag `component:NAME` for each of
     `names`: the components its tests test. *)
  val tag : string list -> 'a Test.tree -> 'a Test.tree

  (* `library path` is the library `path` lies in, the deepest directory
     above it under lib with a library.build in the file system, or `NONE`
     when there is none. *)
  val library : string -> string option

  (* `plans ()` is what the plan of each build file git tracks outside
     tests reaches, as pairs of the build file and a path.

     That is the directories of its libraries, the sources of its units
     and the build files it reads. It runs `bin/rune --plan` on each,
     several at once; a build file that cannot be planned reaches nothing.

     Raises: `Fail` when git or bin/rune cannot be run. *)
  val plans : unit -> (string * string) list

  (* `users (m, plans) path` is the components of the build files whose
     plans reach `path`, each once: those a change to `path` can break.

     A plan in `plans` reaches `path` when it lists it, or the library it
     lies in (`library`). Applied to `(m, plans)` alone it indexes the plans
     once for many paths.

     Example: `users (parse "rune.build\tcompiler\nsrc/isa/*\tisa\n", [("rune.build", "src/isa/isa.sml")]) "src/isa/isa.sml" = ["compiler"]` *)
  val users : map * (string * string) list -> string -> string list

  (* `touched {map, changed, users}` is the components a change of the
     paths `changed` touched, and the paths `map` cannot place.

     The components are those of the paths, and those `users` gives for
     each path (those of the build files that reach it). *)
  val touched : {map : map, changed : string list, users : string -> string list}
                -> {components : string list, unmapped : string list}
end
