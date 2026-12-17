-- rows: lib.systemexit.exitfailure
-- Report 2010 40: exitFailure is exitWith (ExitFailure exitfail), exitfail the implementation's: rhc's is 1, and what
-- follows it is not done.
module Main (main) where

import System.Exit

main :: IO ()
main = do
  putStrLn "before"
  exitFailure
  putStrLn "not reached"
