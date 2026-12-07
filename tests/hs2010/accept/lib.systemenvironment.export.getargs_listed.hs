-- rows: lib.systemenvironment.export.getprogname lib.systemenvironment.export.getenv
-- Report 2010 39: module System.Environment exports getArgs, getProgName and getEnv: an import that lists each
-- compiles, and each name is used.
module Main (main) where

import System.Environment (getArgs, getProgName, getEnv)

environment :: (IO [String], IO String, String -> IO String)
environment = (getArgs, getProgName, getEnv)

main :: IO ()
main = return ()
