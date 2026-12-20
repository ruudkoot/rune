(* File-system include resolution for a C translation unit.

   Area: Compiler and languages *)
signature C_FILES =
sig
  (* `read path` reads original bytes without newline conversion and uses
     an absolute canonical file name as the source identity.

     Raises: `IO.Io` or `OS.SysErr` for unreadable sources. *)
  val read : string -> {file : string, text : string}
  (* `resolver roots` searches quoted includes beside their source before
     searching the ordered include roots.

     Roots also use absolute canonical identities, including native drive paths.
     Angle includes search roots.
     `include_next` continues after the root containing the source.
     A found but unreadable source reports its I/O error.

     Raises: `OS.SysErr` for an invalid include root. *)
  val resolver : string list -> CPreprocess.resolver
end
