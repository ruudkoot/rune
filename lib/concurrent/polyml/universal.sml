(* Universal: an exception for each tag.

   Implements: UNIVERSAL *)
structure Universal :> UNIVERSAL =
struct
  type universal = exn
  datatype 'a tag = Tag of {inject : 'a -> exn, project : exn -> 'a option}
  fun 'a tag () =
    let exception E of 'a
    in Tag {inject = E, project = fn E x => SOME x | _ => NONE} end
  fun tagInject (Tag {inject, ...}) x = inject x
  fun tagIs (Tag {project, ...}) u = isSome (project u)
  fun tagProject (Tag {project, ...}) u = case project u of SOME x => x | NONE => raise Match
end
