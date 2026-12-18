-- rows: lib.systemexit.exitwith lib.r.systemexit.exitcode lib.systemexit.data.exitcode lib.systemexit.inst.eqexitcode lib.systemexit.inst.ordexitcode lib.systemexit.inst.readexitcode lib.systemexit.inst.showexitcode
-- Report 2010 40: ExitCode's ExitSuccess and ExitFailure with its Eq, Ord, Read and Show instances (derived ones'
-- meaning, constructors in that order); exitWith (ExitFailure 3) ends the program with status 3, and what follows
-- it is not done. The buffered output is written at the end (N21: rhc keeps 98's behaviour).
module Main (main) where

import System.Exit
import System.IO

main :: IO ()
main = do
  print (ExitFailure 3 == ExitFailure 3, ExitSuccess == ExitFailure 0, ExitFailure 1 /= ExitFailure 2)
  print (ExitSuccess < ExitFailure 1, compare (ExitFailure 2) (ExitFailure (-1)), maximum [ExitFailure 1, ExitSuccess])
  print (show (ExitFailure 2), show (ExitFailure (-2)), showsPrec 11 (ExitFailure 4) "", show [ExitSuccess])
  print (read "ExitSuccess" :: ExitCode, read " ( ExitFailure  (-7) ) " :: ExitCode, read "[ExitFailure 1]" :: [ExitCode])
  putStr "buffered"
  _ <- exitWith (ExitFailure 3) :: IO Int
  putStrLn "not reached"
