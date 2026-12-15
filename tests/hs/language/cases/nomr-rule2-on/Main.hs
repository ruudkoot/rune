{-# LANGUAGE NoMonomorphismRestriction #-}
module Main where
-- s generalised: show itself
s = show
main :: IO ()
main = putStrLn (s 1 ++ s True)
