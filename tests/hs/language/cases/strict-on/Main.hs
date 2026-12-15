{-# LANGUAGE Strict #-}
-- X1's probe under Strict: g's argument is a bang pattern, so `g undefined`
-- is a bottom, as GHC's is ("Prelude.undefined")
module Main where
g :: Int -> Int
g x = 1
main :: IO ()
main = print (g undefined)
