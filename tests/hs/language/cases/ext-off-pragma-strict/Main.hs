{-# LANGUAGE Haskell2010, NoStrict #-}
-- Strict on by -X, off by the header, the last step: g's argument is lazy
-- again (1), and StrictData, which Strict turned on, stays on, as GHC's
-- does (impliedXFlags), so T's field is strict and `T undefined` a bottom.
module Main (main) where

data T = T Int

g :: Int -> Int
g _ = 1

f :: T -> Int
f (T _) = 2

main :: IO ()
main = do
  print (g undefined)
  print (f (T undefined))
