(* TerminalSession: terminal session management on Rune's terminal.

   Implements: TERMINAL_SESSION *)
structure TerminalSession = TerminalSessionFn (structure Device = Device)
