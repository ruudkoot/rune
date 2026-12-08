-- Report 2010 40: exitSuccess is exitWith ExitSuccess: the program ends there, successfully (status 0), at any type.
module Main (main) where

import System.Exit

main :: IO ()
main = do
  putStrLn "before"
  n <- exitSuccess :: IO Int
  print (n + 1)
