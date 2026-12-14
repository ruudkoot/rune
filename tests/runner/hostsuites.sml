(* The hosts' suites of the inventory (docs/testing.md, Hosts), apart from
   tests/runner/hosts.sml, which programs compile without the library
   test/unit, the one of Test. *)
structure HostSuites =
struct
  (* a test of the host suites of what it requires: each requirement
     host:NAME is a tag of it too, which make check-hosts selects *)
  fun suites requires t = List.foldl (fn (r, t) => if String.isPrefix "host:" r then Test.tag r t else t) t requires
  (* a test of the host suite of `name`, which requires the host *)
  fun suite name t = suites ["host:" ^ name] (Test.requires ["host:" ^ name] t)
end
