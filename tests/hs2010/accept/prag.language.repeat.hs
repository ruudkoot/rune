-- Report 2010 12.3: a supported feature enabled several times is permitted: PatternGuards by two pragmas, twice in
-- the second, and on the command line (the program's .cargs).
{-# LANGUAGE PatternGuards #-}
{-# LANGUAGE PatternGuards, PatternGuards #-}
module Main (main) where

main :: IO ()
main = print (case Just (4 :: Int) of { m | Just n <- m -> n; _ -> 0 })
