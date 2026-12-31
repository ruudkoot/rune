(* Paths as text: taking them apart, putting them together, and nothing else.

   Every function here works on the string alone. None of them touches the
   file system, so a path may name nothing and still be split, joined and
   canonicalised.

   A path is a volume, a flag saying whether it is absolute, and a list of
   arcs -- the pieces between the separators. `fromString` and `toString`
   convert between the string and that triple, and the rest is built on them.
   An arc may be empty: `"a/"` has the arcs `["a", ""]`, and that empty arc
   is kept, because dropping it would change what the path means to some
   systems.

   Area: The operating system

   See also: `OS_FILE_SYS`, `OS`, `SUBSTRING`

   Implementation: `OS.Path/host-syntax`. Unix uses `/` with no volume.
   Windows accepts `/` and `\`, writes `\`, and recognizes drive volumes
   such as `C:` and absolute UNC volumes such as `\\server\share`. A drive
   without a root, such as `C:a`, is relative. Canonical Windows paths retain
   native case and bytes, including WTF-8. Volumes compare without ASCII case;
   path components compare exactly so case-sensitive directories stay distinct.

   Reading: `OS.Path.validVolume/windows-root`. The specification lists
   root-relative Windows paths such as `\a` as absolute, although its
   validVolume paragraph excludes an empty absolute volume. Rune permits
   that volume so these paths can be split and rebuilt. UNC server/share
   volumes extend the drive-volume model. Separator spelling is normalized
   by toString on Windows, so the textual inverse law applies to paths
   already written with backslashes.

   Pinned by: `OS.Path.fromString/windows-*`,
   `OS.Path.validVolume/windows-*`, `OS.Path.mkCanonical/windows-*` *)
signature OS_PATH =
sig
  (* Raised when a path cannot be built: an argument is not of the shape the operation needs.

     `mkAbsolute` and `mkRelative` raise it when `relativeTo` is not
     absolute, and `mkRelative` when `path` is absolute and `relativeTo` is
     not.

     Example: `(mkAbsolute {path = "a", relativeTo = "b"} handle Path =>
     "Path") = "Path"` *)
  exception Path

  (* Raised when an arc holds something no arc may hold.

     Implementation: `OS.Path.InvalidArc/what-is-invalid`. On Unix an arc is
     invalid exactly when it contains a `/`. Windows also rejects `\` and
     arcs starting with a drive volume, such as `C:x`. *)
  exception InvalidArc

  (* The arc that names the directory above: `".."`.

     Example: `parentArc = ".."` *)
  val parentArc : string

  (* The arc that names the directory itself: `"."`.

     Example: `currentArc = "."` *)
  val currentArc : string

  (* `fromString p` is `p` taken apart into whether it is absolute, its volume, and its arcs.

     Reading: `OS.Path.fromString/empty-arcs`. The arcs are the pieces
     between the separators, empty ones included: `"/"` gives `[""]`, `"//"`
     gives `["", ""]`, `"a/"` gives `["a", ""]`, and `""` gives no arcs at
     all.

     Example: `fromString "/a/b" = {isAbs = true, vol = "", arcs = ["a", "b"]}`

     Example: `fromString "a//b" = {isAbs = false, vol = "", arcs = ["a", "",
     "b"]}`

     Example: `fromString "" = {isAbs = false, vol = "", arcs = []}` *)
  val fromString : string -> {isAbs : bool, vol : string, arcs : string list}

  (* `toString {isAbs, vol, arcs}` is the path those three make.

     Raises: `Path` if `vol` is no valid volume for `isAbs`; `InvalidArc` if
     an arc is not a valid arc.

     Reading: `OS.Path.toString/inverts-fromString`. "`fromString o
     toString` is the identity" holds except for the absolute path with no
     arcs, which no string produces; where it cannot hold, the exception
     `Path` counts as holding too.

     Pinned by: `OS.Path.fromString/inverts-toString-random`

     Example: `toString {isAbs = false, vol = "", arcs = ["a", "b"]} = "a/b"` *)
  val toString : {isAbs : bool, vol : string, arcs : string list} -> string

  (* `validVolume {isAbs, vol}` is `true` when `vol` is a volume a path of that kind may have.

     On Unix the only volume is the empty one. Windows also accepts ASCII
     drive letters followed by `:`, and UNC server/share volumes for
     absolute paths. An empty volume permits a current-drive rooted path.

     Example: `validVolume {isAbs = true, vol = ""} = true`

     Example: `validVolume {isAbs = true, vol = "C:"} = false` *)
  val validVolume : {isAbs : bool, vol : string} -> bool

  (* `getVolume p` is the volume of `p`, the empty string on Unix.

     Example: `getVolume "/a/b" = ""` *)
  val getVolume : string -> string

  (* `getParent p` is the path of the directory that holds what `p` names.

     It is `p` itself exactly when `p` is a root.

     Reading: `OS.Path.getParent/trailing-separator`. For a path that ends in
     a separator the parent arc is appended after it: `"a/"` gives `"a/.."`
     and `"a///"` gives `"a///.."`.

     Example: `getParent "a/b" = "a"`

     Example: `getParent "a" = "."`

     Example: `getParent "/" = "/"`

     Example: `getParent "." = ".."` *)
  val getParent : string -> string

  (* `splitDirFile p` is `p` split into everything but its last arc, and that last arc.

     Example: `splitDirFile "a/b/c" = {dir = "a/b", file = "c"}`

     Example: `splitDirFile "a/b/" = {dir = "a/b", file = ""}`

     Law: `joinDirFile (splitDirFile p) = p` for `p <> ""` when `let val arcs =
     #arcs (fromString p) in List.all (fn a => a <> "") (List.take (arcs,
     length arcs - 1)) end`, and it is run for `p` from `BasisDataArb.path`: an
     empty arc before the last, as in `"a//b"`, is lost

     Counterexample: `joinDirFile (splitDirFile "//") = "//"`, for an empty arc
     before the last is lost. *)
  val splitDirFile : string -> {dir : string, file : string}

  (* `joinDirFile {dir, file}` is the path of `file` inside `dir`.

     Raises: `InvalidArc` if `file` is not a valid arc.

     Reading: `OS.Path.joinDirFile/undoes-splitDirFile`. It undoes
     `splitDirFile` on every path of the specification's table except the
     empty one.

     Pinned by: `OS.Path.joinDirFile/row-*`

     Example: `joinDirFile {dir = "a", file = "b"} = "a/b"` *)
  val joinDirFile : {dir : string, file : string} -> string

  (* `dir p` is the `dir` part of `splitDirFile p`.

     Law: `dir p = #dir (splitDirFile p)`, and it is run for `p` from
     `BasisDataArb.path`

     Example: `dir "a/b/c" = "a/b"` *)
  val dir : string -> string

  (* `file p` is the `file` part of `splitDirFile p`: the last arc of `p`.

     Example: `file "a/b/c" = "c"` *)
  val file : string -> string

  (* `splitBaseExt p` is `p` split into what comes before the extension and the extension.

     The extension is the text after the right-most `.` of the last arc, when
     that `.` is not the first character of the arc and something follows it;
     otherwise there is none.

     Reading: `OS.Path.splitBaseExt/base-keeps-empty-arcs`. The base is
     everything to the left of the extension, empty arcs and all: `"a//c.x"`
     has the base `"a//c"`.

     Example: `splitBaseExt "a.tar.gz" = {base = "a.tar", ext = SOME "gz"}`

     Example: `splitBaseExt ".profile" = {base = ".profile", ext = NONE}`

     Law: `joinBaseExt (splitBaseExt p) = p`, and it is run for `p` from
     `BasisDataArb.path` *)
  val splitBaseExt : string -> {base : string, ext : string option}

  (* `joinBaseExt {base, ext}` is `base` with `ext` appended after a `.`, or `base` alone when `ext` is `NONE`.

     Example: `joinBaseExt {base = "a", ext = SOME ""} = "a"` *)
  val joinBaseExt : {base : string, ext : string option} -> string

  (* `base p` is the `base` part of `splitBaseExt p`.

     Example: `base "a.tar.gz" = "a.tar"` *)
  val base : string -> string

  (* `ext p` is the `ext` part of `splitBaseExt p`.

     Example: `ext "a.b/c" = NONE`, for the extension is that of the last
     arc. *)
  val ext : string -> string option

  (* `mkCanonical p` is `p` with the current arcs dropped, the parent arcs cancelled where they can be, and the separators made single.

     Implementation: `OS.Path.mkCanonical/windows-native-case`. Rune preserves
     Windows path case instead of following the specification's lowercase-only
     system note. NTFS directories and WSL shares can be case sensitive;
     lowercasing can produce a different object or a nonexistent path. Use
     `OS.FileSys.fileId` to compare filesystem identities across aliases.

     Pinned by: `OS.Path.mkCanonical/windows-lowercase`

     Reading: `OS.Path.mkCanonical/root-current-arc`. `"/."` becomes `"/"`,
     because "redundant current arcs are removed", although the
     specification's list of canonical paths has `"/."` among them; every
     host agrees on `"/"`.

     Pinned by: `OS.Path.isCanonical/example-root-current-arc`

     Example: `mkCanonical "a/./b/../c//" = "a/c"`

     Example: `mkCanonical "" = "."`

     Example: `mkCanonical "../a" = "../a"`

     Example: `mkCanonical "/.." = "/"` *)
  val mkCanonical : string -> string

  (* `isCanonical p` is `true` when `p` is what `mkCanonical` would give.

     Implementation: `OS.Path.isCanonical/windows-native-case`. Native-case
     Windows paths are canonical under Rune's case-preserving model.

     Pinned by: `OS.Path.isCanonical/windows-case`

     Law: `isCanonical p = (mkCanonical p = p)`, and it is run for `p` from
     `BasisDataArb.path`

     Example: `isCanonical "a/../b" = false` *)
  val isCanonical : string -> bool

  (* `mkAbsolute {path, relativeTo}` is `path` read as lying under `relativeTo`, canonicalised.

     `path` is given back unchanged when it is already absolute.

     Raises: `Path` if `relativeTo` is not absolute -- also when `path`
     already is.

     Example: `mkAbsolute {path = "../b", relativeTo = "/a/c"} = "/a/b"` *)
  val mkAbsolute : {path : string, relativeTo : string} -> string

  (* `mkRelative {path, relativeTo}` is `path` written as a path from `relativeTo`.

     Raises: `Path` if `relativeTo` is not absolute -- also when `path` is
     already relative.

     Reading: `OS.Path.mkRelative/what-is-kept`. `relativeTo` is
     canonicalised first, while the arcs of `path` are kept as written, a
     trailing empty arc included: `"/a/b/"` relative to `"/a/c"` is
     `"../b/"`. A root alone has no arcs to keep. Where the first arc kept is
     an empty one, `"."` goes before it, for a path that begins with an empty
     arc is not relative: `"//a"` relative to `"/"` is `".//a"`.

     Pinned by: `OS.Path.mkRelative/an-empty-arc-first`,
     `OS.Path.mkAbsolute/inverts-mkRelative-random`,
     `OS.Path.mkRelative/is-relative-random`

     Example: `mkRelative {path = "/a/b/c", relativeTo = "/a/d"} = "../b/c"`

     Law: `mkAbsolute {path = mkRelative {path = p, relativeTo = q}, relativeTo
     = q} = p` for `isCanonical p andalso isAbsolute p andalso isCanonical q
     andalso isAbsolute q`, and it is run for `p` from
     `BasisDataArb.canonicalAbsolutePath` and `q` from
     `BasisDataArb.canonicalAbsolutePath`; a path that is not canonical comes
     back canonical *)
  val mkRelative : {path : string, relativeTo : string} -> string

  (* `isAbsolute p` is `true` when `p` starts from a root.

     Example: `isAbsolute "/a" = true` *)
  val isAbsolute : string -> bool

  (* `isRelative p` is `true` when `p` does not start from a root.

     Law: `isRelative p = not (isAbsolute p)`, and it is run for `p` from
     `BasisDataArb.path`

     Example: `isRelative "a/b" = true` *)
  val isRelative : string -> bool

  (* `isRoot p` is `true` when `p` is a canonical absolute path with no arcs below the root.

     Implementation: `OS.Path.isRoot/windows-native-case`. A native drive root
     is canonical with either letter case, consistently with `mkCanonical`.

     Pinned by: `OS.Path.isRoot/windows-uppercase`

     Reading: `OS.Path.isRoot/double-separator`. `"/"` is a root and `"//"`
     is not: the second has an empty arc under the root.

     Example: `isRoot "/" = true` *)
  val isRoot : string -> bool

  (* `concat (p, q)` is `q` read as lying under `p`.

     Raises: `Path` if `q` is absolute, or has a nonempty volume different
     from that of `p`. Windows drive and UNC volumes compare without ASCII
     letter case.

     Reading: `OS.Path.concat/keeps-the-parent-arc`. The arcs of `q` are
     appended to those of `p` without cancelling: a `p` that ends in the
     parent arc keeps it. A trailing empty arc of `p` is absorbed by the
     join.

     Example: `concat ("a/", "b") = "a/b"` *)
  val concat : string * string -> string

  (* `fromUnixPath p` is the path that `p` names on this system, `p` itself on Unix.

     Raises: `InvalidArc` if an arc of `p` cannot be one here.

     Example: `fromUnixPath "a/b" = "a/b"` *)
  val fromUnixPath : string -> string

  (* `toUnixPath p` is `p` written in Unix syntax, `p` itself on Unix.

     Raises: `Path` if `p` has a volume that Unix syntax cannot write.

     Example: `toUnixPath "/a/b" = "/a/b"` *)
  val toUnixPath : string -> string
end
