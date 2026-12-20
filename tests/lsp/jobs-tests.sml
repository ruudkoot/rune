structure RuneLspJobsTests =
struct
  structure J=RuneLspJobs
  structure V=RuneLspWorkerWire
  val check=Expect.that
  fun fixture action =
    let val (vm,worker)=case CommandLine.arguments () of [vm,worker] => (vm,worker) | _ => raise Fail "worker paths required"
        val jobs=J.new {command=vm,args=[worker],timeout=Time.fromSeconds 10,cancelGrace=Time.fromMilliseconds 50,maxPending=8}:string J.t
    in (action jobs before J.close jobs) handle error => (J.close jobs;raise error) end
  fun payload () =
    let val documents=RuneLspDocuments.new (LspProtocol.Utf8,{maxDocuments=1,maxDocumentBytes=1000,maxTotalBytes=1000,
          maxDocumentLines=100,maxTotalLines=100})
        val _=RuneLspDocuments.openDocument (documents,{uri="untitled:queue",languageId="sml",version=1,text="val x=1\n"})
        val platform=if List.exists (fn (name,value) => name="sysname" andalso value="Windows") (Posix.ProcEnv.uname ())
          then LspUri.Windows else LspUri.Posix
        val workspace=RuneLspWorkspace.new {platform=platform,lib="lib"}
    in V.Object [("op",V.Bytes "discover"),("uri",V.Bytes "untitled:queue"),
      ("state",RuneLspWorkerModel.capture (workspace,documents))] end
  fun collect (jobs,count) =
    let val until=Time.+ (Time.now (),Time.fromSeconds 20)
        fun loop all=if length all>=count then List.rev all else
          if Time.> (Time.now (),until) then raise Fail "job completion timeout" else
          let val events=J.pump (jobs,OS.IO.poll (J.descriptors jobs,SOME (Time.fromMilliseconds 20)))
              val events=List.filter (fn J.Restarted => false | J.Progress _=>false | _ => true) events
          in loop (List.rev events @ all) end
    in J.tick jobs;loop [] end
  fun priorities ()=fixture (fn jobs =>
    let val body=payload ()
        val _=J.submit (jobs,{key=SOME "background",priority=100,data="superseded",payload=body})
        val _=J.submit (jobs,{key=SOME "background",priority=100,data="background",payload=body})
        val _=J.submit (jobs,{key=NONE,priority=0,data="foreground",payload=body})
        val events=collect (jobs,3)
        fun label (J.Cancelled name)="cancel:" ^ name | label (J.Done (name,_))="done:" ^ name
          | label (J.Failed (name,message))=raise Fail (name ^ ": " ^ message)
          | label (J.Rejected (name,error))=raise Fail (name ^ ": " ^ #message error)
          | label (J.Progress _)="progress" | label J.Restarted="restart"
    in check ("foreground precedes coalesced background",List.map label events=["cancel:superseded","done:foreground","done:background"]) end)
  fun queuedCancellation ()=fixture (fn jobs =>
    let val id=J.submit (jobs,{key=NONE,priority=0,data="cancelled",payload=payload ()})
        val ()=J.cancel (jobs,id)
    in check ("queued cancellation finishes once",case collect (jobs,1) of [J.Cancelled "cancelled"] => true | _ => false) end)
  fun failedStartup () =
    let val jobs=J.new {command="/no/runelsp/worker",args=[],timeout=Time.fromSeconds 1,cancelGrace=Time.zeroTime,maxPending=2}:string J.t
        val _=J.submit (jobs,{key=NONE,priority=0,data="missing",payload=payload ()})
        val events=collect (jobs,1)
        val ()=J.close jobs
        val message=case events of [J.Failed("missing",message)]=>message | _=>"unexpected startup events"
    in check ("startup failure completes with the launch path and job: " ^ message,
      String.isSubstring "/no/runelsp/worker" message andalso String.isSubstring "job 0" message) end
  fun typedRejection ()=fixture (fn jobs =>
    let val _=J.submit (jobs,{key=NONE,priority=0,data="expired",payload=V.Object [("op",V.Bytes "query"),
          ("snapshot",V.Bytes "not-retained"),("method",V.Bytes "textDocument/hover"),("params",V.Object [])]})
        val events=collect (jobs,1)
    in check ("worker rejection retains its code separately from infrastructure failure",case events of
      [J.Rejected ("expired",error)] => #code error=LspProtocol.contentModified | _ => false) end)
  fun informativeTimeout ()=fixture(fn jobs=>
    let val J.Jobs{command,args,worker,active,queue,phase,started,events,...}=jobs
        val process=RuneLspWorkerProcess.start{command=command,args=args,limits=Subprocess.unlimited}
        val RuneLspWorkerProcess.Process{pid,...}=process
        val uri="file:///project%20with%20spaces/%CE%BB/rune-main.sml"
        val id=J.submit(jobs,{key=NONE,priority=0,data="deadline",payload=V.Object[("op",V.Bytes "query"),
          ("uri",V.Bytes uri),("snapshot",V.Bytes "snapshot-55"),("method",V.Bytes "textDocument/completion"),
          ("state",V.Bytes "captured-source-sentinel")]})
        val ()=(worker:=SOME process;active:=SOME(hd(!queue));queue:=[];
          started:=SOME(Timer.startRealTimer(),Time.fromSeconds 11);phase:=J.Working(Timer.startRealTimer(),Time.fromSeconds 10))
        val ()=J.message(jobs,V.Object[("op",V.Bytes "progress"),("id",V.Integer id),
          ("phase",V.Bytes "project-selected"),("file",V.Bytes "file:///project/rune.build"),("context",V.Bytes "rune")])
        val ()=J.message(jobs,V.Object[("op",V.Bytes "progress"),("id",V.Integer id),
          ("phase",V.Bytes "unit-elaborated"),("file",V.Bytes "/project with spaces \206\187/elaborate.sml"),
          ("checked",V.Integer 187),("reused",V.Integer 2)])
        val ()=check("progress is metadata, not a completed job",List.all(fn J.Progress _=>true | _=>false)(!events))
        (* then the worker says nothing for longer than the limit *)
        val ()=phase:=J.Working(Timer.startRealTimer(),Time.fromSeconds ~1)
        val ()=J.tick jobs
        val message=case List.find(fn J.Failed("deadline",_)=>true | _=>false)(!events) of
          SOME(J.Failed(_,message))=>message | _=>raise Fail "deadline did not fail a silent worker"
        val ()=check("a lost worker says why, once",isSome(J.takeLoss jobs) andalso not(isSome(J.takeLoss jobs)))
    in check("deadline identifies worker, job, request, source, project and last phase",
      List.all(fn text=>String.isSubstring text message)["analysis worker exceeded its deadline",
        "worker PID " ^ Int.toString pid,"job " ^ IntInf.toString id,"textDocument/completion",uri,
        "snapshot-55","context: rune","rune.build","unit-elaborated","elaborate.sml","checked 187","reused 2","limit 10.000 s"]);
      check("failure metadata excludes captured source/state",not(String.isSubstring "captured-source-sentinel" message))
    end)
  fun metadataBounds ()=
    let val path=String.implode(List.tabulate(10000,fn _=> #"x")) ^ "/tail\n\255\206\187.sml"
        val shown=J.preview path
    in check("metadata stays bounded and escapes controls and invalid native bytes",size shown<1100 andalso
      String.isSubstring "tail\\x0A\\xFF" shown andalso not(String.isSubstring "\n" shown)) end
  (* A deadline is a limit on silence (D28): progress of any kind extends a
     job's, so that a check at scale goes on as long as it reports; a worker
     that reports nothing is lost; cancellation's grace is not extended. *)
  fun workspaceDeadlines () =
    let fun scenario (opName,age,cancelling,progress) =
          let val jobs=J.new {command="unused",args=[],timeout=Time.fromSeconds 1,
                cancelGrace=Time.fromMilliseconds 50,maxPending=1}:string J.t
              val J.Jobs {active,queue,phase,started,events,planned,...}=jobs
              val id=J.submit(jobs,{key=NONE,priority=0,data="deadline",
                payload=V.Object[("op",V.Bytes opName)]})
              val expired=(Timer.startRealTimer(),Time.fromSeconds ~2)
              val ()=(active:=SOME(hd(!queue));queue:=[];
                started:=SOME(Timer.startRealTimer(),Time.fromSeconds age);planned:=SOME 13;
                phase:=(if cancelling then J.Cancelling expired else J.Working expired))
              val ()=case progress of NONE => () | SOME name =>
                J.message(jobs,V.Object[("op",V.Bytes "progress"),("id",V.Integer id),
                  ("phase",V.Bytes name),("file",V.Bytes "file:///project/main.sml"),("context",V.Bytes "project")])
              val ()=J.tick jobs
              val failed=List.exists(fn J.Failed _=>true | _=>false)(!events)
              val ended=case !phase of J.Idle=>true | _=>false
          in J.close jobs;(failed,ended) end
    in check("a new workspace context gets its own deadline",scenario("workspace",0,false,SOME "project-selected")=(false,false));
      check("13 contexts can exceed the old four-context overall cap",scenario("workspace",5,false,SOME "project-selected")=(false,false));
      check("unit progress extends a context's deadline",scenario("workspace",0,false,SOME "unit-start")=(false,false));
      check("a sweep has no overall cap, only a limit on silence",scenario("workspace",900,false,SOME "unit-start")=(false,false));
      check("a document check's progress extends its deadline",scenario("check",600,false,SOME "unit-elaborated")=(false,false));
      check("planning's progress extends its deadline",scenario("check",0,false,SOME "planning")=(false,false));
      check("a silent document check is lost at its deadline",scenario("check",0,false,NONE)=(true,true));
      check("a silent sweep is lost at its deadline",scenario("workspace",0,false,NONE)=(true,true));
      check("progress cannot extend cancellation grace",#2(scenario("workspace",0,true,SOME "unit-start"))) end
  fun liveProgress () =
    let val jobs=J.new {command="unused",args=[],timeout=Time.fromSeconds 30,
          cancelGrace=Time.fromMilliseconds 50,maxPending=1}:string J.t
        val J.Jobs {active,queue,phase,started,events,reported,planned,...}=jobs
        val id=J.submit(jobs,{key=NONE,priority=0,data="progress",payload=V.Object
          [("op",V.Bytes "workspace"),("state",V.Bytes "source-sentinel")]})
        val ()=(active:=SOME(hd(!queue));queue:=[];started:=SOME(Timer.startRealTimer(),Time.fromSeconds 6);
          phase:=J.Working(Timer.startRealTimer(),Time.fromSeconds 30))
        fun update (name,file,extra)=J.message(jobs,V.Object
          ([("op",V.Bytes "progress"),("id",V.Integer id),("phase",V.Bytes name),("file",V.Bytes file)] @ extra))
        val ()=update("workspace-planned","",[("contexts",V.Integer 13)])
        val ()=update("workspace-context-start","",[("contextIndex",V.Integer 1)])
        val ()=update("project-selected","file:///project/rune.build",[("context",V.Bytes "rune")])
        fun messages()=List.mapPartial(fn J.Progress(_,text)=>SOME text | _=>NONE)(List.rev(!events))
        val ()=check("the workspace plan's context count is kept",!planned=SOME 13)
        val ()=check("context changes are visible immediately",length(messages())=2 andalso
          List.exists(fn text=>String.isSubstring "context 1/13: rune" text)(messages()))
        val ()=started:=SOME(Timer.startRealTimer(),Time.fromSeconds 130)
        val ()=J.tick jobs
        val ()=check("a progressing 13-context workspace survives 120 seconds without waiting in the test",
          case !phase of J.Working _=>true | _=>false)
        val ()=started:=SOME(Timer.startRealTimer(),Time.fromSeconds 6)
        val ()=update("unit-start","/project with spaces/lower.sml",[("checked",V.Integer 216),("reused",V.Integer 4)])
        val ()=check("per-unit output is throttled",length(messages())=2)
        val ()=reported:=SOME(Timer.startRealTimer(),Time.fromSeconds 6)
        val ()=J.tick jobs
        val ()=check("heartbeat includes current source, work and elapsed time",length(messages())=3 andalso
          List.exists(fn text=>List.all(fn part=>String.isSubstring part text)
            ["/project with spaces/lower.sml","216 checked, 4 reused","elapsed"])(messages()))
        val ()=J.message(jobs,V.Object[("id",V.Integer id),("result",V.Null)])
        val ()=check("completion is visible and captured source is excluded",length(messages())=4 andalso
          List.exists(fn text=>String.isSubstring "Analysis finished" text)(messages()) andalso
          List.all(fn text=>not(String.isSubstring "source-sentinel" text))(messages()))
    in J.close jobs end
  (* B35: timeouts and elapsed measurements run on monotonic Timer rather than
     wall-clock Time.now (). *)
  fun monotonicTimer () =
    let val jobs=J.new {command="unused",args=[],timeout=Time.fromMilliseconds 25,
          cancelGrace=Time.fromMilliseconds 25,maxPending=1}:string J.t
        val J.Jobs {active,queue,phase,started,events,...}=jobs
        val _=J.submit (jobs,{key=NONE,priority=0,data="timer",payload=V.Object [("op",V.Bytes "check")]})
        val ()=(active:=SOME (hd (!queue));queue:=[];
          started:=SOME (Timer.startRealTimer (),Time.zeroTime);
          phase:=J.Working (Timer.startRealTimer (),Time.fromMilliseconds 25))
        val ()=J.tick jobs
        val ()=check ("fresh timer does not expire immediately",
          case !phase of J.Working _ => true | _ => false)
        val ()=ignore (OS.IO.poll ([],SOME (Time.fromMilliseconds 45)))
        val ()=J.tick jobs
        val failed=List.exists (fn J.Failed ("timer",_) => true | _ => false) (!events)
        val loss=J.takeLoss jobs
        val ()=check ("expired monotonic timer fails silent job",
          failed andalso (case !phase of J.Idle => true | _ => false))
        val ()=check ("loss explanation reports non-negative elapsed seconds",
          case loss of SOME msg => String.isSubstring "elapsed 0." msg | NONE => false)
    in J.close jobs end
end
structure RuneLspJobsTestMain=Main (struct
  val name="lsp-jobs"
  val tests=Test.describe "lsp-jobs" [Test.it "priority-and-coalescing" RuneLspJobsTests.priorities,
    Test.it "queued-cancellation" RuneLspJobsTests.queuedCancellation,Test.it "failed-startup" RuneLspJobsTests.failedStartup,
    Test.it "typed-rejection" RuneLspJobsTests.typedRejection,
    Test.it "informative-timeout" RuneLspJobsTests.informativeTimeout,
    Test.it "workspace-context-deadlines" RuneLspJobsTests.workspaceDeadlines,
    Test.it "live-analysis-progress" RuneLspJobsTests.liveProgress,
    Test.it "monotonic-timer-timeouts" RuneLspJobsTests.monotonicTimer,
    Test.it "bounded-error-metadata" RuneLspJobsTests.metadataBounds]
end)
val ()=RuneLspJobsTestMain.main ()
