-- Report 2010 3.17.1: n+k patterns are gone (the preface's list of removals; pat -> lpat qconop pat | lpat, and no
-- lpat is `var + integer`), so `f (n+1) = n` is refused, where Haskell 98 matched it on 1 and above (R15).
module Main (main) where

f :: Int -> Int
f (n+1) = n
f _ = 0

main :: IO ()
main = print (f 3)
