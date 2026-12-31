(* Self-contained verification of M4 Deliverable 1 infrastructure:
   `MidSupport`, `MidBuilder`, `SectionedStoreFn`, `BackendCli`, `StoreCli`,
   `UnitStore.dropOthers`, `MidPipeline.{codeSettings,codeLintLevel}`, and
   `Emit`/`Link` `RLB1` pre-linked base `.rbc` assembly. *)
structure TestStore = SectionedStoreFn (struct
  val magic = "TST"
  val version = 1
  val tool = "testtool"
  val storeDirName = ".testtool"
  val envVar = "RUNE_TESTTOOL_STORE"
end)

structure MidInfraTests =
struct
  structure M = Mid
  structure MB = MidBuilder
  structure MS = MidSupport

  exception TestFail of string

  fun assert (cond : bool, msg : string) : unit =
    if cond then () else raise TestFail msg

  fun assertEqStr (got : string, want : string, msg : string) : unit =
    if got = want then ()
    else raise TestFail (msg ^ ": got \"" ^ got ^ "\", want \"" ^ want ^ "\"")

  fun assertEqInt (got : int, want : int, msg : string) : unit =
    if got = want then ()
    else raise TestFail (msg ^ ": got " ^ Int.toString got ^ ", want " ^ Int.toString want)

  fun rmTree (p : string) : unit =
    if (OS.FileSys.isLink p handle OS.SysErr _ => false) then
      (OS.FileSys.remove p handle OS.SysErr _ => ())
    else if (OS.FileSys.isDir p handle OS.SysErr _ => false) then
      let
        val ds = OS.FileSys.openDir p
        fun loop () =
          case OS.FileSys.readDir ds of
            NONE => ()
          | SOME "." => loop ()
          | SOME ".." => loop ()
          | SOME name => (rmTree (OS.Path.joinDirFile {dir = p, file = name}); loop ())
        val () =
          loop ()
          handle e => (OS.FileSys.closeDir ds handle _ => (); raise e)
        val () = OS.FileSys.closeDir ds
      in
        OS.FileSys.rmDir p handle OS.SysErr _ => ()
      end
    else
      (OS.FileSys.remove p handle OS.SysErr _ => ())

  fun withTempDir (f : string -> unit) : unit =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val () = OS.FileSys.mkDir base
    in
      (f base; rmTree base) handle e => (rmTree base; raise e)
    end

  fun containsSub (needle : string, haystack : string) : bool =
    String.isSubstring needle haystack

  (* ---- 1. MidBuilder types, target integer bounds, AST helpers ---- *)

  fun testMidBuilderBoundsAndHelpers () : unit =
    let
      val savedBits = !Target.intBits
      fun restore () = Target.intBits := savedBits
    in
      (Target.intBits := 63;
       assert (MB.fitsFixnum (IntInf.fromInt 0), "63-bit fits 0");
       assert (MB.fixMax () = IntInf.- (IntInf.pow (IntInf.fromInt 2, 62), IntInf.fromInt 1), "63-bit fixMax");
       assert (not (MB.fitsFixnum (IntInf.pow (IntInf.fromInt 2, 62))), "63-bit rejects 2^62");
       Target.intBits := 64;
       assert (MB.fitsFixnum (IntInf.pow (IntInf.fromInt 2, 62)), "64-bit fits 2^62");
       assert (MB.fixMax () = IntInf.- (IntInf.pow (IntInf.fromInt 2, 63), IntInf.fromInt 1), "64-bit fixMax");
       assert (MB.mulSafeMax () = IntInf.- (IntInf.pow (IntInf.fromInt 2, 30), IntInf.fromInt 1), "64-bit mulSafeMax");
       restore ())
      handle e => (restore (); raise e);

      (* a place by its line and column, in a source that is registered *)
      Source.register (Source.fromString ("places.txt", "one\n  two\nthree"));
      assert (MB.placeAt {file = "places.txt", line = 2, col = 3} = SOME {file = "places.txt", start = 6, stop = 6}, "placeAt a line and a column");
      assert (Option.mapPartial Source.lineColOf (MB.placeAt {file = "places.txt", line = 3, col = 1}) = SOME ("places.txt", 3, 1),
              "placeAt read back");
      assert (MB.placeAt {file = "places.txt", line = 3, col = 99} = SOME {file = "places.txt", start = 15, stop = 15}, "placeAt past the text's end");
      assert (MB.placeAt {file = "places.txt", line = 0, col = 0} = NONE, "placeAt of no line");
      Source.unregister "places.txt";
      assert (MB.placeAt {file = "places.txt", line = 2, col = 3} = NONE, "placeAt of no source");

      (* Check IntInf base-30 limb emission and Real emission don't raise *)
      let
        val big = IntInf.pow (IntInf.fromInt 2, 100)
        val e1 = MB.emitIntInf (big, fn a => M.Return (M.Atom a))
        val e2 = MB.emitIntInf (IntInf.~ big, fn a => M.Return (M.Atom a))
        val e3 = MB.emitReal (0.0 / 0.0, fn a => M.Return (M.Atom a))
        val e4 = MB.emitReal (~0.0, fn a => M.Return (M.Atom a))
        val e5 = MB.emitReal (1.0 / 0.0, fn a => M.Return (M.Atom a))
        val e6 = MB.emitReal (~1.0 / 0.0, fn a => M.Return (M.Atom a))
        val e7 = MB.emitVector (Ty.int, MB.cInt 0, [MB.cInt 1, MB.cInt 2], fn a => M.Return (M.Atom a))
        val _ = (e1, e2, e3, e4, e5, e6, e7)
      in
        assert (containsSub ("0.0", MidText.show [M.Do ([], e3)]), "emitReal NaN");
        assert (containsSub ("~0.0", MidText.show [M.Do ([], e4)]), "emitReal -0.0");
        ()
      end;

      (* Check compileWholeMid on a trivial program *)
      let
        val prog = [M.Do ([], MB.letU (MB.prim1 ("print", Ty.string, Ty.unit, MB.cStr "hi\n"), M.Return (M.Atom M.Unit)))]
        val code = MB.compileWholeMid prog
      in
        assert (not (null (#funcs code)), "compileWholeMid produced functions")
      end;

      (* what the passes keep of a unit for those after it says nothing of a
         unit of Mid, and stays *)
      let
        val g = MB.fresh () and x = MB.fresh ()
        fun made () =
          String.concat (UnitFile.chunks (0, MB.compileMidUnit
            {identity = "tables",
             mid = [M.Val (x, ([], Ty.int), M.Return (MB.prim2 ("int_add", Ty.int, Ty.int, Ty.int, MB.aGlob g, MB.cInt 1)))],
             imports = [(g, {unit = "other", number = 1}, ([], Ty.int), false)], exports = [(x, "x")],
             onError = fn msg => TestFail msg}))
        val alone = made ()
        val constants = !Simplify.constantsBefore
      in
        StampTable.insert (constants, g, MB.cInt 99);
        assert (made () = alone, "a constant of a unit before is none of an import's");
        assert (isSome (StampTable.find (!Simplify.constantsBefore, g)), "a compile of Mid leaves the passes' tables as they were");
        StampTable.remove (constants, g)
      end
    end

  (* a unit's name and a unit's Mid, as the driver reads them again *)
  fun testNames () : unit =
    (assertEqStr (Workspace.sourceOf (SOME "lib", "list:list.sml#2"), "lib/list/list.sml", "where a library's unit was");
     assertEqStr (Workspace.sourceOf (SOME "lib", "/a:b/c.sml#2"), "/a:b/c.sml", "where a unit named by a path from the root was");
     assert ((ignore (UnitMid.relocate ("", fn f => f)); false) handle UnitMid.Bad _ => true, "a unit's Mid cut short is refused"))

  (* ---- 2. MidSupport, MidBuilder.compileMidUnit, and Emit/Link RLB1 ---- *)

  fun mkHelperUnit (tgt : string) : Link.unitCode * Link.key =
    let
      val savedTgt = !CompilerSettings.target
      val () = CompilerSettings.target := tgt
      val fnSt = MB.fresh ()
      val pSt = MB.fresh ()
      val addBody =
        MB.let1 (Ty.int, MB.prim2 ("int_add", Ty.int, Ty.int, Ty.int, MB.aVar pSt, MB.cInt 10),
                 fn r => M.Return (M.Atom r))
      val fdef : M.fundef = {
        name = fnSt,
        label = SOME "TestSup.add_ten",
        place = NONE,
        tyvars = [],
        params = [(pSt, Ty.int)],
        result = Ty.int,
        body = addBody
      }
      val gSt = MB.fresh ()
      val gDef = M.Val (gSt, ([], Ty.int), M.Return (M.Atom (MB.cInt 7)))
      val mid = [gDef, M.Funs [fdef], M.Do ([], M.Return (M.Atom M.Unit))]
      val u =
        MB.compileMidUnit {
          identity = "test_sup",
          mid = mid,
          imports = [],
          exports = [(fnSt, "TestSup.add_ten"), (gSt, "TestSup.g")],
          onError = fn msg => TestFail msg
        }
      val () = CompilerSettings.target := savedTgt
    in
      (u, {unit = "test_sup", number = MB.exportNumber "TestSup.add_ten"})
    end

  fun mkTailUnit (tgt : string, supLayer : MS.layer) : Link.unitCode =
    let
      val savedTgt = !CompilerSettings.target
      val () = CompilerSettings.target := tgt
      val reg = MB.newImportRegistry ()
      val addTenSt =
        MB.supportSym {
          reg = reg,
          layer = supLayer,
          name = "TestSup.add_ten",
          argTy = Ty.int,
          resTy = Ty.int,
          isFun = true,
          onMissing = fn msg => TestFail msg
        }
      (* Also check duplicate supportSym returns same stamp *)
      val addTenSt2 =
        MB.supportSym {
          reg = reg,
          layer = supLayer,
          name = "TestSup.add_ten",
          argTy = Ty.int,
          resTy = Ty.int,
          isFun = true,
          onMissing = fn msg => TestFail msg
        }
      val () = assertEqInt (addTenSt, addTenSt2, "supportSym deduplicates")
      val body =
        MB.let1 (Ty.int, MB.appG (addTenSt, [MB.cInt 32]), fn sum =>
          MB.let1 (Ty.string, MB.prim1 ("int_to_string", Ty.int, Ty.string, sum), fn s =>
            MB.letU (MB.prim1 ("print", Ty.string, Ty.unit, s),
              MB.letU (MB.prim1 ("print", Ty.string, Ty.unit, MB.cStr "\n"),
                M.Return (M.Atom M.Unit)))))
      val mid = [M.Do ([], body)]
      val u =
        MB.compileMidUnit {
          identity = "test_tail",
          mid = mid,
          imports = MB.importEntries reg,
          exports = [],
          onError = fn msg => TestFail msg
        }
      val () = CompilerSettings.target := savedTgt
    in
      u
    end

  (* what ends a program: the unit that a layer has last *)
  fun mkEndUnit (tgt : string) : Link.unitCode =
    let
      val savedTgt = !CompilerSettings.target
      val () = CompilerSettings.target := tgt
      val u =
        MB.compileMidUnit {
          identity = "basis:epilogue.sml@test",
          mid = [M.Do ([], MB.letU (MB.prim1 ("print", Ty.string, Ty.unit, MB.cStr "the end\n"), M.Return (M.Atom M.Unit)))],
          imports = [],
          exports = [],
          onError = fn msg => TestFail msg
        }
      val () = CompilerSettings.target := savedTgt
    in
      u
    end

  (* A unit's file: one who reads it while another is written in its place
     has the old one whole; and one with any four of its bytes made a number
     that no count, place or stamp is, is read or refused by Bad, and by
     nothing else. *)
  fun unitFiles (tmpDir : string, tgt : string, fp : int, u : Link.unitCode, other : Link.unitCode) : unit =
    let
      val path = OS.Path.joinDirFile {dir = tmpDir, file = "unit_" ^ tgt ^ ".rbu"}
      val () = UnitFile.write (path, fp, u)
      val old = StoreCli.readBytes path
      val reader = BinIO.openIn path
      val () = UnitFile.write (path, fp, other)
      val seen = Byte.bytesToString (BinIO.inputAll reader) before BinIO.closeIn reader
      val () = assert (seen = old, "a unit's file is replaced, not written over, on " ^ tgt)
      val () = assert (StoreCli.readBytes path = String.concat (UnitFile.chunks (fp, other)), "the unit's file is the new one on " ^ tgt)
      val numbers = ["\127\255\255\255", "\255\255\255\255", "\000\000\000\128", "\255\255\255\063", "\255\255\255\127", "\000\000\001\192"]
      fun damaged at =
        List.app (fn n =>
          let val s = String.substring (old, 0, at) ^ n ^ String.extract (old, at + 4, NONE)
          in
            (ignore (UnitFile.read s) handle UnitFile.Bad _ => ());
            (ignore (UnitFile.namedOf s) handle UnitFile.Bad _ => ())
          end
          handle e => raise TestFail ("a unit damaged at byte " ^ Int.toString at ^ " raises " ^ exnName e ^ " on " ^ tgt)) numbers
      fun from at = if at + 4 > String.size old then () else (damaged at; from (at + 1))
    in from 0 end

  (* A function of two parameters that its own unit does not use as a value
     has no closure in its global (Lower.naryValues): a unit after it calls
     it, and one that names it as a value is refused where the two are
     linked. *)
  fun manyParameters (tmpDir : string, tgt : string) : unit =
    let
      val savedTgt = !CompilerSettings.target
      val () = CompilerSettings.target := tgt
      val (sub, x, y) = (MB.fresh (), MB.fresh (), MB.fresh ())
      val unitOf = fn (identity, mid, imports, exports) =>
        MB.compileMidUnit {identity = identity, mid = mid, imports = imports, exports = exports, onError = fn msg => TestFail msg}
      val lib =
        unitOf ("many_lib",
                [M.Funs [{name = sub, label = SOME "sub", place = NONE, tyvars = [], params = [(x, Ty.int), (y, Ty.int)], result = Ty.int,
                          body = MB.let1 (Ty.int, MB.prim2 ("int_sub", Ty.int, Ty.int, Ty.int, MB.aVar x, MB.aVar y),
                                          fn r => M.Return (M.Atom r))}]],
                [], [(sub, "sub")])
      val reg = MB.newImportRegistry ()
      val sub' = MB.registerImport (reg, {unit = "many_lib", number = MB.exportNumber "sub"}, [Ty.int, Ty.int], Ty.int, true)
      fun user (identity, call) =
        unitOf (identity,
                [M.Do ([], MB.let1 (Ty.int, call, fn n =>
                             MB.let1 (Ty.string, MB.prim1 ("int_to_string", Ty.int, Ty.string, n), fn s =>
                               MB.letU (MB.prim1 ("print", Ty.string, Ty.unit, s), M.Return (M.Atom M.Unit)))))],
                MB.importEntries reg, [])
      fun link u =
        MS.linkWithSupport {units = [lib, u, mkEndUnit tgt], target = tgt, out = OS.Path.joinDirFile {dir = tmpDir, file = "many_" ^ tgt ^ ".rbc"}}
      val () = link (user ("many_call", MB.appG (sub', [MB.cInt 5, MB.cInt 3])))
      val given = MB.fresh ()
      val value =
        unitOf ("many_value",
                [M.Val (given, ([], Ty.arrow (Ty.int, Ty.arrow (Ty.int, Ty.int))), M.Return (M.Atom (MB.aGlob sub')))],
                MB.importEntries reg, [(given, "given")])
      val refused = (link value; false) handle Error.Bug msg => containsSub ("a global is set by no unit before", msg)
      val () = CompilerSettings.target := savedTgt
    in
      assert (refused, "a function of two parameters named as a value by a later unit is refused on " ^ tgt)
    end

  fun testSupportAndRlb1 (tmpDir : string) : unit =
    let
      (* Verify missing loadDir / empty loadFiles raise SupportError without leaking FDs *)
      fun expectSupportErr (name : string, f : unit -> 'a) : unit =
        let val ok = (ignore (f ()); false) handle MS.SupportError _ => true
        in assert (ok, name ^ " should raise SupportError") end
      val () = expectSupportErr ("loadFiles []", fn () => MS.loadFiles [])
      val missingDir = OS.Path.joinDirFile {dir = tmpDir, file = "no-such-layer"}
      fun repeatMissing 0 = ()
        | repeatMissing n = (expectSupportErr ("loadDir missing", fn () => MS.loadDir missingDir); repeatMissing (n - 1))
      val () = repeatMissing 10
      (* Also test loadDir when units manifest itself is a directory (causes IO.Io on inputAll) *)
      val badLayerDir = OS.Path.joinDirFile {dir = tmpDir, file = "bad-layer"}
      val badUnitsDir = OS.Path.joinDirFile {dir = badLayerDir, file = "units"}
      val () = (OS.FileSys.mkDir badLayerDir; OS.FileSys.mkDir badUnitsDir)
      fun repeatDirUnits 0 = ()
        | repeatDirUnits n = (expectSupportErr ("loadDir dir-as-units", fn () => MS.loadDir badLayerDir); repeatDirUnits (n - 1))
      val () = repeatDirUnits 10

      (* Export collision detection in MidBuilder.compileMidUnit *)
      val dupOk =
        (ignore (MB.compileMidUnit {
           identity = "dup_test",
           mid = [M.Do ([], M.Return (M.Atom M.Unit))],
           imports = [],
           exports = [(1, "dup_name"), (2, "dup_name")],
           onError = fn msg => TestFail msg
         });
         false)
        handle TestFail msg => containsSub ("collide on link number", msg)
      val () = assert (dupOk, "compileMidUnit detects export collision")

      (* Test MidSupport.loadDir, formatManifest, merge, and RLB1 parity on both targets *)
      fun testTarget (tgt : string) : unit =
        let
          val fp = MS.fingerprintOfTarget tgt
          val (baseU1, _) = mkHelperUnit tgt
          val supDir = OS.Path.joinDirFile {dir = tmpDir, file = "sup_" ^ tgt}
          val () = OS.FileSys.mkDir supDir
          val u1Path = OS.Path.joinDirFile {dir = supDir, file = "sup.rbu"}
          val () = UnitFile.write (u1Path, fp, baseU1)
          val endPath = OS.Path.joinDirFile {dir = supDir, file = "end.rbu"}
          val () = UnitFile.write (endPath, fp, mkEndUnit tgt)
          val () = unitFiles (tmpDir, tgt, fp, baseU1, mkEndUnit tgt)
          val () = manyParameters (tmpDir, tgt)
          val manifestPath = OS.Path.joinDirFile {dir = supDir, file = "units"}
          val () =
            let val out = TextIO.openOut manifestPath in
              (TextIO.output (out, u1Path ^ "\n" ^ endPath ^ "\n"); TextIO.closeOut out)
              handle e => (TextIO.closeOut out handle _ => (); raise e)
            end
          val layer = MS.loadDir supDir
          (* a name a manifest gives is the layer's own file, and not one of
             the directory the program runs in *)
          val () =
            let
              val here = OS.FileSys.getDir ()
              val otherDir = OS.Path.joinDirFile {dir = tmpDir, file = "other_" ^ tgt}
              val () = OS.FileSys.mkDir otherDir
              val () = StoreCli.writeBytes (OS.Path.joinDirFile {dir = otherDir, file = "sup.rbu"}, "no unit")
              val namesDir = OS.Path.joinDirFile {dir = tmpDir, file = "names_" ^ tgt}
              val () = OS.FileSys.mkDir namesDir
              val () = UnitFile.write (OS.Path.joinDirFile {dir = namesDir, file = "sup.rbu"}, fp, baseU1)
              val () = StoreCli.writeBytes (OS.Path.joinDirFile {dir = namesDir, file = "units"}, "sup.rbu\n")
              val () = OS.FileSys.chDir otherDir
              val n = (List.length (MS.units (MS.loadDir namesDir)) handle e => (OS.FileSys.chDir here; raise e)) before OS.FileSys.chDir here
            in assertEqInt (n, 1, "a layer's units by the names in its directory") end
          val () = assertEqStr (MS.target layer, tgt, "MidSupport.target")
          val () = assertEqInt (MS.fingerprint layer, fp, "MidSupport.fingerprint")
          val () = assert (isSome (MS.find (layer, "TestSup.add_ten")), "MidSupport.find")
          val () = assert (isSome (MS.findWithArity (layer, "TestSup.add_ten", 1)), "MidSupport.findWithArity")
          val () = assert (not (null (MS.findAll (layer, "TestSup.add_ten"))), "MidSupport.findAll")
          val () = assert (containsSub ("TestSup.add_ten", MS.formatManifest layer), "MidSupport.formatManifest")
          val merged = MS.merge (layer, MS.empty tgt)
          val () = assertEqInt (List.length (MS.units merged), 2, "MidSupport.merge units")
          val (others, ends) = MS.parted (MS.units layer)
          val () = assertEqInt (List.length others, 1, "MidSupport.parted: what a base image is made of")
          val () = assertEqStr (String.concatWith " " (List.map #identity ends), #identity (MS.ending supDir), "MidSupport.ending")
          val noEndDir = OS.Path.joinDirFile {dir = tmpDir, file = "no_end_" ^ tgt}
          val () = OS.FileSys.mkDir noEndDir
          val () =
            let val out = TextIO.openOut (OS.Path.joinDirFile {dir = noEndDir, file = "units"}) in
              (TextIO.output (out, u1Path ^ "\n"); TextIO.closeOut out)
              handle e => (TextIO.closeOut out handle _ => (); raise e)
            end
          val () = expectSupportErr ("ending of a layer without one", fn () => MS.ending noEndDir)

          val tailU = mkTailUnit (tgt, layer)
          val rblPath = OS.Path.joinDirFile {dir = tmpDir, file = "base_" ^ tgt ^ ".rbl"}
          val incRbcPath = OS.Path.joinDirFile {dir = tmpDir, file = "inc_" ^ tgt ^ ".rbc"}
          val fullRbcPath = OS.Path.joinDirFile {dir = tmpDir, file = "full_" ^ tgt ^ ".rbc"}
          val () = LinkBase.writePrelinkedBase {
            baseDigest = "dig123",
            target = tgt,
            units = others,
            outPath = rblPath
          }
          val () = assert (EmitBase.baseHeaderMatches {
            path = rblPath,
            expectedTarget = tgt,
            expectedFingerprint = fp,
            expectedDigest = "dig123"
          }, "EmitBase.baseHeaderMatches true for " ^ tgt)
          val () = assert (not (EmitBase.baseHeaderMatches {
            path = rblPath,
            expectedTarget = tgt,
            expectedFingerprint = fp,
            expectedDigest = "wrong"
          }), "EmitBase.baseHeaderMatches false on wrong digest")
          val () = LinkBase.linkWithBase {
            basePath = rblPath,
            tailUnits = [tailU, MS.ending supDir],
            target = tgt,
            out = incRbcPath
          }
          (* the end stands before the program among these, and is linked last *)
          val () = MS.linkWithSupport {
            units = MS.units layer @ [tailU],
            target = tgt,
            out = fullRbcPath
          }
          val incBytes = StoreCli.readBytes incRbcPath
          val fullBytes = StoreCli.readBytes fullRbcPath
          (* a base without a function, whose file does not say whether the
             target's functions have a representation each *)
          val () = LinkBase.writePrelinkedBase {baseDigest = "none", target = tgt, units = [], outPath = rblPath}
          val () = LinkBase.linkWithBase {basePath = rblPath, tailUnits = others @ [tailU, MS.ending supDir], target = tgt, out = incRbcPath}
        in
          assert (incBytes = fullBytes, "RLB1 incremental .rbc equals full link byte-for-byte on " ^ tgt);
          assert (StoreCli.readBytes incRbcPath = fullBytes, "a program linked after an empty base equals full link on " ^ tgt)
        end
    in
      testTarget "registers";
      testTarget "stack"
    end

  (* ---- 3. SectionedStoreFn + B19..B23 + UnitStore.dropOthers ---- *)

  fun testStoreAndBugs (tmpDir : string) : unit =
    let
      val savedFuel = !Pass.fuel
      val savedLint = !Pass.lintGiven
      fun restore () = (Pass.fuel := savedFuel; Pass.lintGiven := savedLint)
    in
      ((* B19: Pass.fuel must affect MidPipeline.codeSettings and TestStore.codeConfiguration *)
       let
         val () = Pass.fuel := NONE
         val c0 = TestStore.codeConfiguration [("lang", "test")]
         val () = Pass.fuel := SOME 5
         val c1 = TestStore.codeConfiguration [("lang", "test")]
       in
         assert (c0 <> c1, "B19: Pass.fuel changes codeConfiguration");
         assert (List.exists (fn (k, v) => k = "fuel" andalso v = "5") (MidPipeline.codeSettings ()),
                 "B19: MidPipeline.codeSettings includes fuel")
       end;

       (* B20: holdsBy must inspect non-"dep " usages even when prior matches *)
       let
         val h : TestStore.head = {
           usages = [("dep foo", "fp1"), ("inc bar.txt", "hash1")],
           exports = "exp1",
           level = 1,
           prior = "prior1"
         }
         val sawDep = ref false
         fun judge1 us =
           (List.app (fn (k, _) => if String.isPrefix "dep " k then sawDep := true else ()) us;
            TestStore.differing (fn (k, _) => if k = "inc bar.txt" then "hash2" else "?") us)
         val v1 = TestStore.holdsBy {level = 1, prior = fn () => SOME "prior1", judge = judge1} h
         val () = assert (not (!sawDep), "B20: dep usages skipped when prior matches")
         val () = case v1 of UnitStore.Refused _ => () | _ => raise TestFail "B20: changed non-dep usage must refuse"
         fun judge2 us = TestStore.differing (fn (k, _) => if k = "inc bar.txt" then "hash1" else "?") us
         val v2 = TestStore.holdsBy {level = 1, prior = fn () => SOME "prior1", judge = judge2} h
       in
         case v2 of UnitStore.Stands => () | _ => raise TestFail "B20: matching non-dep usage must stand"
       end;

       (* B21: front-end lintLevel decoupled from RegVerify.level () *)
       Pass.lintGiven := SOME 2;
       assertEqInt (TestStore.lintLevel (), 2, "B21: front-end lintLevel stays 2");
       assert (MidPipeline.codeLintLevel () <= 2, "B21: MidPipeline.codeLintLevel <= 2");

       (* B22: storeFor normalizes SOME "" to NONE *)
       assert (TestStore.storeFor {given = SOME "", none = false, root = "a.src"} = NONE,
               "B22: storeFor (SOME \"\") = NONE");
       assert (TestStore.storeFor {given = SOME "custom", none = false, root = "a.src"} = SOME "custom",
               "B22: storeFor (SOME custom) = SOME custom");
       assert (TestStore.storeFor {given = NONE, none = false, root = "sub/a.src"} = SOME "sub/.testtool",
               "B22: storeFor (NONE) in sub/");

       (* B23: store + find + findVerify + UnitStore.dropOthers *)
       let
         val storeRoot = OS.Path.joinDirFile {dir = tmpDir, file = "store"}
         val cfg = TestStore.configuration (TestStore.baseSettings ())
         val k = TestStore.key ("u1", [("a", "h1")])
         val _ = TestStore.store {
           dir = storeRoot,
           settings = TestStore.baseSettings (),
           config = cfg,
           key = k,
           entry = {
             head = {usages = [], exports = "ex", level = 2, prior = ""},
             sections = {iface = "IF", parts = fn 0 => "P0" | _ => "", count = 1}
           }
         }
         val holdsOk = TestStore.holds {level = 1, current = fn _ => "?"}
         val found1 = TestStore.find {overlay = storeRoot, layers = [], config = cfg, key = k, holds = holdsOk}
         val () = case found1 of UnitStore.Found _ => () | _ => raise TestFail "find hit"
         val foundV = TestStore.findVerify {overlay = SOME storeRoot, layers = [], config = cfg, key = k, holds = holdsOk}
         val () = case foundV of UnitStore.Found _ => () | _ => raise TestFail "B23: findVerify hit"
         (* Write a second configuration with a foreign identity and test UnitStore.dropOthers *)
         val otherCfg = "foreign_cfg"
         val _ = UnitStore.store (TestStore.format, [("tool", "testtool"), ("identity", "other_identity_xyz")])
                   (storeRoot, otherCfg, k,
                    {head = {usages = [], exports = "ex", level = 2, prior = ""},
                     sections = {iface = "IF", parts = fn _ => "P0", count = 1}})
         val dropped = UnitStore.dropOthers (storeRoot, Config.identity)
         val () = assertEqInt (dropped, 1, "UnitStore.dropOthers dropped 1 foreign config")
         val stillThere = TestStore.findVerify {overlay = SOME storeRoot, layers = [], config = cfg, key = k, holds = holdsOk}
         val () = case stillThere of UnitStore.Found _ => () | _ => raise TestFail "own config preserved after dropOthers"
         (* an entry's parts, of one made here, whose parts end by its count,
            and of one read, which is stored again as it is *)
         val made = {iface = "IF", parts = fn i => "P" ^ Int.toString i, count = 2}
         val () = assert (TestStore.partsOf made = ["P0", "P1"], "the parts of an entry made here")
         val () =
           case found1 of
             UnitStore.Found (e, sum) =>
               let val again = TestStore.store {dir = storeRoot, settings = TestStore.baseSettings (), config = cfg,
                                                key = TestStore.key ("u2", []), entry = e}
               in assertEqStr (again, sum, "an entry read and stored again") end
           | _ => ()
         (* an entry of the overlay that is refused hides none of a layer *)
         val overlay = OS.Path.joinDirFile {dir = tmpDir, file = "overlay"}
         val _ = TestStore.store {dir = overlay, settings = TestStore.baseSettings (), config = cfg, key = k,
                                  entry = {head = {usages = [], exports = "ex", level = 0, prior = ""}, sections = made}}
         val () =
           case TestStore.findVerify {overlay = SOME overlay, layers = [storeRoot], config = cfg, key = k, holds = holdsOk} of
             UnitStore.Found (e, _) => assert (TestStore.partsOf (#sections e) = ["P0"], "the layer's entry")
           | _ => raise TestFail "findVerify looks in no layer past an entry it refuses"
       in
         ()
       end;
       restore ())
      handle e => (restore (); raise e)
    end

  (* ---- 4. BackendCli and StoreCli ---- *)

  fun testCliAndLinkMemo (tmpDir : string) : unit =
    let
      val savedLevel = !Pass.level
      val savedFuel = !Pass.fuel
      val savedOnly = !Pass.only
      val savedAlso = !Pass.also
      val savedTarget = !CompilerSettings.target
      val savedLint = !Pass.lintGiven
      val savedDump = !Pass.dumpAfter
      val savedStats = !Pass.stats
      val savedCount = !Pass.counting
      val savedCasts = !Lower.checkCasts
      val savedRt = !CompilerSettings.midRoundTrip
      val savedMid = !MidOptions.current
      val savedBits = !Target.intBits
      fun restore () =
        (Pass.level := savedLevel;
         Pass.fuel := savedFuel;
         Pass.only := savedOnly;
         Pass.also := savedAlso;
         CompilerSettings.target := savedTarget;
         Pass.lintGiven := savedLint;
         Pass.dumpAfter := savedDump;
         Pass.stats := savedStats;
         Pass.counting := savedCount;
         Lower.checkCasts := savedCasts;
         CompilerSettings.midRoundTrip := savedRt;
         MidOptions.current := savedMid;
         Target.intBits := savedBits)
    in
      (Lower.checkCasts := false;
       assert (StoreCli.isDefaultCodeSettings (), "the default settings");
       Lower.checkCasts := true;
       assert (not (StoreCli.isDefaultCodeSettings ()), "code whose casts are checked is no code of theirs");
       Lower.checkCasts := false;
       assert (BackendCli.count (0, "99999999999999999999999999999") = NONE, "BackendCli.count overflow -> NONE");
       assert (BackendCli.count (1, "0") = NONE, "BackendCli.count below least");
       assert (BackendCli.count (0, "42") = SOME 42, "BackendCli.count 42");
       assert (BackendCli.splitOnDoubleDash ["-O2", "a.sml", "--", "arg1"] = (["-O2", "a.sml"], ["arg1"]),
               "BackendCli.splitOnDoubleDash");

       let
         val bCfg : BackendCli.config = {
           allowPasses = SOME BackendCli.validPasses,
           allowIntBits = true,
           onIntBits = NONE,
           allowCheckCasts = true,
           allowMidRoundTrip = true,
           allowDumpBefore = true,
           allowTwoArg = true
         }
         fun runB args =
           case args of
             [] => []
           | a :: r =>
               case BackendCli.step bCfg args of
                 BackendCli.Handled rest => runB rest
               | BackendCli.Refused msg => raise TestFail ("BackendCli unexpected Refused: " ^ msg)
               | BackendCli.Other => a :: runB r
         val leftover = runB ["-O2", "--target=stack", "--fuel=7", "--passes=shake,lift",
                              "--int-bits=64", "--check-casts", "--mid-roundtrip",
                              "--loopify=on", "--inline-size=30", "--rounds=4", "--flatten-join=off", "--copy-budget=200",
                              "file.sml"]
         val two = MidOptions.atLevel 2
         fun refused (arg, want) =
           case BackendCli.step bCfg [arg] of
             BackendCli.Refused msg => assertEqStr (msg, want, "BackendCli refuses " ^ arg)
           | _ => raise TestFail ("BackendCli took " ^ arg)
       in
         assert (leftover = ["file.sml"], "BackendCli consumed all backend flags");
         assertEqInt (!Pass.level, 2, "BackendCli -O2");
         assertEqStr (!CompilerSettings.target, "stack", "BackendCli --target=stack");
         assert (Option.isSome (!Pass.fuel) andalso Option.valOf (!Pass.fuel) = 7, "BackendCli --fuel=7");
         assert (!Lower.checkCasts, "BackendCli --check-casts");
         assert (!CompilerSettings.midRoundTrip, "BackendCli --mid-roundtrip");
         assert (#loopify (!MidOptions.current) = MidOptions.On, "BackendCli --loopify=on");
         (* Simplify's limits and mono's: the level's, but where a flag
            set one (ir-and-optimization M2, M3) *)
         assert (MidOptions.limits 2 = {inlineSize = 30, specialiseSize = #specialiseSize two, growth = #growth two,
                                        rounds = 4, flattenJoin = false, copyBudget = 200}, "BackendCli Simplify's limits");
         assert (List.exists (fn kv => kv = ("inline-size", "30")) (MidOptions.settings ()), "MidOptions.settings inline-size");
         assert (List.exists (fn kv => kv = ("copy-budget", "200")) (MidOptions.settings ()), "MidOptions.settings copy-budget");
         assert (#rounds (MidOptions.atLevel 1) < #rounds two, "-O1 has fewer rounds than -O2");
         assert (#inlineSize (MidOptions.atLevel 1) < #inlineSize two, "-O1 inlines less than -O2");
         assert (#inlineSize two <= #inlineSize (MidOptions.atLevel 3), "-O3 inlines at least what -O2 does");
         refused ("--inline-size=12x", "--inline-size requires a number from 0 to 1000000, not 12x");
         refused ("--rounds=0", "--rounds requires a number from 1 to 1000000, not 0");
         refused ("--growth=1000001", "--growth requires a number from 0 to 1000000, not 1000001");
         refused ("--flatten-join=yes", "--flatten-join requires on or off, not yes");
         refused ("--copy-budget=-1", "--copy-budget requires a number from 0 to 1000000, not -1");
         (* --native: an output of register bytecode, or a word why not *)
         assert (BackendCli.nativeUsage NONE = NONE, "BackendCli.nativeUsage without --native");
         assert (runB ["--native", "--runtime", "DIR", "a"] = ["a"], "BackendCli --native --runtime");
         assert (!CompilerSettings.runtimeDir = SOME "DIR", "BackendCli --runtime");
         assert (not (StoreCli.memoFits {whole = false}), "StoreCli.memoFits --native");
         assertEqStr (valOf (BackendCli.nativeUsage (SOME "p")), "--native makes native code of register bytecode: not with --target=stack",
                      "BackendCli.nativeUsage --target=stack");
         assert (runB ["--target=registers"] = [], "BackendCli --target=registers");
         assertEqStr (valOf (BackendCli.nativeUsage NONE), "--native compiles: give -o FILE", "BackendCli.nativeUsage without -o");
         assert (BackendCli.nativeUsage (SOME "p") = NONE, "BackendCli.nativeUsage -o p");
         assert (!CompilerSettings.nativeTarget = NONE, "BackendCli --native names no target");
         assert (runB ["--native=aarch64-linux", "a"] = ["a"], "BackendCli --native=TARGET");
         assert (!CompilerSettings.nativeTarget = SOME "aarch64-linux", "BackendCli --native=TARGET sets the target");
         refused ("--native=vax", "--native=TARGET requires " ^ String.concatWith " or " CompilerSettings.nativeTargets ^ ", not vax");
         CompilerSettings.native := false;
         CompilerSettings.nativeTarget := NONE;
         CompilerSettings.runtimeDir := NONE;
         CompilerSettings.target := "stack";
         (* passes beside those of --passes, or of the level; `all`, those
            no level runs (R58) *)
         assert (runB ["--with-passes=once", "--with-passes", "valfun,all"] = [], "BackendCli --with-passes");
         assert (List.exists (fn kv => kv = ("with-passes", "once,valfun,all")) (MidPipeline.codeSettings ()),
                 "codeSettings holds --with-passes");
         assert (Pass.enabled ("once", 2) andalso Pass.enabled ("shake", 0) andalso not (Pass.enabled ("simplify", 1)),
                 "--with-passes adds to --passes=shake,lift");
         assert (Pass.enabled ("nothing", Pass.noLevel), "--with-passes=all runs what no level runs");
         Pass.only := NONE; Pass.also := ["once"];
         assert (Pass.enabled ("simplify", 1) andalso not (Pass.enabled ("nothing", Pass.noLevel)), "--with-passes adds to the level's");
         assert (not (StoreCli.isDefaultCodeSettings ()), "--with-passes is no default setting");
         Pass.also := [];
         (case BackendCli.step bCfg ["--with-passes=nosuchpass"] of
            BackendCli.Refused msg => assert (String.isPrefix "--with-passes: unknown pass nosuchpass (valid: " msg, "BackendCli refuses --with-passes")
          | _ => raise TestFail "BackendCli took --with-passes=nosuchpass");
         assert (runB ["-O3"] = [], "BackendCli -O3");
         assertEqInt (!Pass.level, 3, "BackendCli -O3 sets the level")
       end;

       (* StoreCli flags & resolvePaths & filterDeltaEvalUnits & withLinkMemo *)
       let
         val sOpts = StoreCli.newStoreOpts ()
         fun runS args =
           case args of
             [] => []
           | a :: r =>
               case StoreCli.step StoreCli.defaultConfig sOpts args of
                 BackendCli.Handled rest => runS rest
               | BackendCli.Refused msg => raise TestFail ("StoreCli unexpected Refused: " ^ msg)
               | BackendCli.Other => a :: runS r
         val left = runS ["--store", "/tmp/st", "--layer", "/tmp/l1", "--snapshot=/tmp/snap",
                          "--verify-store", "--show-units", "prog.sml"]
         val snap = StoreCli.snapshotOpts sOpts
         val resolved = StoreCli.resolvePaths {
           storeFor = TestStore.storeFor,
           store = #store snap,
           noStore = #noStore snap,
           layers = #layers snap,
           snapshot = #snapshot snap,
           whole = #whole snap,
           root = "prog.sml"
         }
       in
         assert (left = ["prog.sml"], "StoreCli left prog.sml");
         assert (#verifyStore snap, "StoreCli --verify-store");
         assert (#showUnits snap, "StoreCli --show-units");
         assert (#storeDir resolved = SOME "/tmp/st", "StoreCli resolvePaths storeDir");
         assert (#readLayers resolved = ["/tmp/l1", "/tmp/snap"], "StoreCli resolvePaths readLayers")
       end;

       let
         val u1 : Link.unitCode = {
           code = {consts = [], nglobals = 0, funcs = [], files = [], inlines = [], nlabels = 0,
                   globalReps = [], expects = Code.expectsNothing},
           identity = "sup1", provenance = NONE, globals = [], imports = [], exports = []
         }
         val u2 : Link.unitCode = {
           code = {consts = [], nglobals = 0, funcs = [], files = [], inlines = [], nlabels = 0,
                   globalReps = [], expects = Code.expectsNothing},
           identity = "eval_only", provenance = NONE, globals = [], imports = [], exports = []
         }
         val delta = StoreCli.filterDeltaEvalUnits ([u1], [u1, u2])
       in
         assertEqInt (List.length delta, 1, "filterDeltaEvalUnits length");
         assertEqStr (#identity (List.hd delta), "eval_only", "filterDeltaEvalUnits identity")
       end;

       let
         val outPath = OS.Path.joinDirFile {dir = tmpDir, file = "memo.rbc"}
         val stored : string option ref = ref NONE
         val events : string list ref = ref []
         val () = StoreCli.withLinkMemo {
           memoFits = true,
           verify = false,
           out = outPath,
           find = fn () => !stored,
           verifyFind = fn () => !stored,
           store = fn b => stored := SOME b,
           produce = fn () => StoreCli.writeBytes (outPath, "BYTES1"),
           onMismatch = fn () => TestFail "mismatch",
           say = fn s => events := s :: !events
         }
         val () = StoreCli.withLinkMemo {
           memoFits = true,
           verify = false,
           out = outPath,
           find = fn () => !stored,
           verifyFind = fn () => !stored,
           store = fn b => stored := SOME b,
           produce = fn () => raise TestFail "should hit cache",
           onMismatch = fn () => TestFail "mismatch",
           say = fn s => events := s :: !events
         }
       in
         assert (!events = ["cached", "compiled"], "withLinkMemo compiled then cached")
       end;
       restore ())
      handle e => (restore (); raise e)
    end

  (* ---- 5. A match whose tags are past a table's room ---- *)

  (* A match of 125,001 constructors, one in eight of 1,000,001, which are
     near enough for a table: the table would have an entry more than a
     SWITCH takes, so that the tags are halved first (Lower.caseFrom). At -O0,
     where no pass folds it; and Mid's own lint would ask for the names of a
     million constructors. *)
  fun testWideCase () : unit =
    let
      val (savedLint, savedLevel) = (!Pass.lintGiven, !Pass.level)
      val () = (Pass.lintGiven := SOME 0; Pass.level := 0)
      val many = Ty.con (Stamp.fresh (), "many", [])
      val (g, x) = (MB.fresh (), MB.fresh ())
      fun returns n = M.Return (M.Atom (MB.cInt n))
      val mid =
        [M.Funs [{name = g, label = SOME "wide", place = NONE, tyvars = [], params = [(x, many)], result = Ty.int,
                  body = M.Case (MB.aVar x, List.tabulate (125001, fn k => (8 * k, returns k)), SOME (returns ~1))}],
         M.Do ([], MB.let1 (Ty.int, MB.appG (g, [M.Con0 (1000000, many)]), fn n =>
                     MB.let1 (Ty.string, MB.prim1 ("int_to_string", Ty.int, Ty.string, n), fn s =>
                       MB.letU (MB.prim1 ("print", Ty.string, Ty.unit, s), M.Return (M.Atom M.Unit)))))]
      val made = (ignore (MB.compileWholeMid mid); "code")
                 handle Error.CompileError (_, why) => why
    in
      Pass.lintGiven := savedLint;
      Pass.level := savedLevel;
      assertEqStr (made, "code", "a match of tags up to 1,000,000")
    end

  fun main () : unit =
    (testMidBuilderBoundsAndHelpers ();
     testNames ();
     withTempDir (fn d =>
       (testSupportAndRlb1 d;
        testStoreAndBugs d;
        testCliAndLinkMemo d));
     testWideCase ();
     print "mid-infra-tests: ALL PASSED\n")
end

val () = MidInfraTests.main ()
