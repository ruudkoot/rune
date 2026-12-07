-- BlockArguments: `do`, a lambda, `let`, `if` and `case` as a function's
-- argument without parentheses; a lambda, `let` and `if` reach as far right
-- as they can, so stand last, and a block that layout closes may be
-- followed by more arguments.
-- GHC 9.4.7 prints the same.
module Main (main) where

when' :: Bool -> IO () -> IO ()
when' b act = if b then act else return ()

twice :: IO () -> IO () -> IO ()
twice a b = a >> b

for :: [a] -> (a -> b) -> [b]
for xs f = map f xs

main :: IO ()
main = do
  when' True do
    putStrLn "in a do block"
  when' False do
    putStrLn "never"
  print (for [1, 2, 3 :: Int] \x -> x * 2)
  print (foldr (+) 0 let xs = [1 .. 10 :: Int] in xs)
  print (negate if length "ab" > 1 then 3 else 4 :: Int)
  print (succ case head "ab" of { 'a' -> 'y'; c -> c })
  twice do { putStrLn "first" } do { putStrLn "second" }
