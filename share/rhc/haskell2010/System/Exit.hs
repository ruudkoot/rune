-- Module System.Exit, chapter 40 of the Haskell 2010 Report, which prints
-- no code for it: rhc's library of Haskell 98's System, the names 2010 gives
-- this module, and base 4.3's exitSuccess, as provenance.tsv says. A
-- modified version of the Report and of 98's code, which does not define
-- Haskell 2010: LICENSE says what was changed.
--
-- How a program ends is 98's chapter 23's, which 2010 dropped (the roadmap's
-- N21; D38 (d)(i)): exitWith flushes every handle and ends the program,
-- which catch does not see; an uncaught error ends it with status 1. Before
-- it ends the program, exitWith runs what is to run at its end, a
-- ForeignPtr's finalizers (PreludeRuntime2010's rtExit; the roadmap's D30).

module System.Exit (
    ExitCode(ExitSuccess, ExitFailure),
    exitWith, exitFailure, exitSuccess
  ) where

import PreludeRuntime                   -- the system's calls (rhc's)
import PreludeRuntime2010 (rtExit)      -- what runs at the end (rhc's)

data ExitCode = ExitSuccess | ExitFailure Int
                deriving (Eq, Ord, Read, Show)

exitWith                :: ExitCode -> IO a
exitWith ExitSuccess    =  rtExit >> primExit 0
exitWith (ExitFailure n)
  | n == 0              =  ioError (primMakeIOError IllegalOperation   -- 0 is no failure's status (98's ruling 57)
                                      "exitWith: ExitFailure 0: a failure's status is not 0" Nothing Nothing)
  | otherwise           =  rtExit >> primExit n

exitFailure             :: IO a
exitFailure             =  exitWith (ExitFailure 1)

exitSuccess             :: IO a
exitSuccess             =  exitWith ExitSuccess
