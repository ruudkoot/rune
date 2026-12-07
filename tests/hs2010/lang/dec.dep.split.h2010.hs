-- Report 2010 4.5.1: Hindley-Milner inference is applied to each declaration group in dependency order. In a
-- `where`, b uses a, whose signature cuts the edge, so b is typed first, a's signature assumed; and twice, used by a
-- signed apply, is a group alone, generalised, so that apply's `where` uses it at Bool.
module Main (main) where

local :: Int -> Int
local n = a n
  where a :: Int -> Int
        a x = if x <= 0 then 0 else b (x - 1)
        b y = a y + 1

apply :: (Int -> Int) -> Int -> Int
apply g x = if twice not True then g (twice g x) else 0
twice f = f . f

main :: IO ()
main = print (local 5, apply (+ 1) 1)
