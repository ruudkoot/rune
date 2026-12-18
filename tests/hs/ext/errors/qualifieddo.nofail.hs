-- QualifiedDo: a constructor's pattern can fail, a newtype's too, so its
-- block names `fail` of the module the qualifier names, here Main itself,
-- by its own name (5.5.1), which has none. GHC 9.4.7 refuses it too
-- ("Not in scope: 'Main.fail'").
module Main (main) where

import Prelude hiding ((>>=), fail)

(>>=) :: [a] -> (a -> [b]) -> [b]
xs >>= k = concatMap k xs

newtype Wrap = Wrap Int

values :: [Int]
values = Main.do
  Wrap n <- [Wrap 1, Wrap 2]
  [n, n]

main :: IO ()
main = print values
