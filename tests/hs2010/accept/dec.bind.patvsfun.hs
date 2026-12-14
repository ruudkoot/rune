-- rows: dec.fun.lhs.var dec.fun.lhs.infix dec.fun.lhs.paren dec.fun.lhs.nestedparen
-- Report 2010 4.4.3: a binding is a pattern binding where its left side is a pat, else a function binding (fixity
-- resolution applied, 4.4.3.1); funlhs as a variable with patterns, an infix definition, and parenthesised forms,
-- nested. Haskell 2010's copy of tests/hs/accept/dec.bind.patvsfun, without 98's note of 4.4.3.2 (dec.note.pat0),
-- which 2010 removes with n+k: `(y + 1) = 3`, an n+k pattern binding there, is no binding in 2010.
module Main (main) where

plus :: Int -> Int -> Int
x `plus` y = x + y

f :: Int -> [Int] -> Int
f x (y:ys) = x + y
f x [] = x

(g x) y = x + y :: Int
((h x) y) z = x + y + z :: Int
(x `q` y) z = x + y + z :: Int

main :: IO ()
main = print (r, 1 `plus` 2, f 1 [2], (g 1 2, h 1 2 3, q 1 2 3))
  where
    x + 1 = (x :: Int)
    r = 4 + 1
