-- rows: lib.systemenvironment.getprogname lib.systemenvironment.getenv lib.systemexit.exitwith lib.systemexit.exitfailure lib.systemexit.exitsuccess
-- Report 2010 39, 40: each function of System.Environment and System.Exit at its Report type, by a signature; running
-- it does nothing. Written by hand from 98's lib.system.getargs_typed, whose system 2010 drops.
module Main (main) where

import System.Environment
import System.Exit

getArgs' :: IO [String]
getArgs' = getArgs

getProgName' :: IO String
getProgName' = getProgName

getEnv' :: String -> IO String
getEnv' = getEnv

exitWith' :: ExitCode -> IO a
exitWith' = exitWith

exitFailure' :: IO a
exitFailure' = exitFailure

exitSuccess' :: IO a
exitSuccess' = exitSuccess

main :: IO ()
main = putStrLn "typed"
