-- Report 2010 3.6: `if exp [;] then exp [;] else exp`: one semicolon at most before `then`, and two are refused.
module Main (main) where

main :: IO ()
main = do { if True ; ; then return () ; else return () }
