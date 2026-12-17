-- rows: exp.guard.let syn10.guard.2 exp.guard.where.scope
-- Report 2010 3.13: `let decls` as a guard always succeeds and binds its names in the guards after it and the body,
-- its block closed by the `,`, `=` or `->` after it (layout's parse-error(t)) or by layout; a refutable pattern of
-- such a `let` is lazy, so it fails nothing; and a `where` scopes over every guard, pattern guards among them.
module Main (main) where

f :: Int -> Int
f x | let y = x = y + 1

g :: Int -> String
g n = case n of
  k | let m = k * k -> show m

h :: [Int] -> Int
h xs
  | (a : b : _) <- xs, let s = a + b, s > lim = s
  | let t = sum xs
  , t > 0 = t + lim
  | otherwise = lim
  where lim = 10

lazyLet :: Maybe Int -> Int
lazyLet m | let Just k = m = 7
          | otherwise = 8

main :: IO ()
main = do
  print (f 1, g 3)
  print (map h [[5, 6], [1, 2], [4], []])
  print (lazyLet Nothing)
