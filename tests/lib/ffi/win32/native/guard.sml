(* libraries: test/unit *)
(* the native backend where no Windows is: what it says before it asks for a function of the system *)
structure Win32NativeGuardTests =
struct
  structure W=Win32NativeFn
    (struct
      fun prepare name=raise Fail("prepared " ^ name)
      fun sizeOf _=0
      fun offset _=0
      fun constant _=IntInf.fromInt 0
      fun close()=()
    end)
  fun refused name body=Test.it name (fn()=>
    Expect.that(name,(ignore(body());false)handle W.Types.Unsupported "native Win32 requires Windows"=>true))
  val tests=Test.describe "ffi/win32/native"
    [refused "a module"(fn()=>W.Kernel.getModuleHandle NONE),
     refused "a pen"(fn()=>W.Gdi.createPen{style=0,width=1,colour=0w0}),
     refused "a brush"(fn()=>W.Gdi.createSolidBrush 0w0)]
end
structure Win32NativeGuardMain=Main(struct val name="ffi/win32/native" val tests=Win32NativeGuardTests.tests end)
val ()=Win32NativeGuardMain.main()
