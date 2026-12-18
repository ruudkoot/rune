-- rows: lib.systemexit.export.exitwith lib.systemexit.export.exitfailure lib.systemexit.export.exitsuccess lib.systemexit.data.exitcode
-- Report 2010 40: module System.Exit exports ExitCode(ExitSuccess, ExitFailure), exitWith, exitFailure and exitSuccess:
-- an import that lists each compiles, each name is used, and ExitFailure takes an Int.
module Main (main) where

import System.Exit (ExitCode (ExitSuccess, ExitFailure), exitWith, exitFailure, exitSuccess)

codes :: [ExitCode]
codes = [ExitSuccess, ExitFailure (1 :: Int)]

ends :: (ExitCode -> IO (), IO (), IO ())
ends = (exitWith, exitFailure, exitSuccess)

main :: IO ()
main = return ()
