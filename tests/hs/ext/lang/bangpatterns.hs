-- BangPatterns (GHC's strict.rst): `!p` evaluates the value and then
-- matches p, in a function's arguments, a lambda's, a case's alternatives,
-- a statement's, a comprehension's and nested in a constructor's; `let !x = e` and `where !x = e` evaluate x before the
-- body, and `let !p = e` matches p before it, though it binds lazily what p
-- binds. A `!` with a space after it, or a closing token right before it, is
-- the operator still. The last line evaluates a bottom no lazy pattern
-- would. GHC 9.4.7 prints the same and ends the same.
module Main (main) where

data P = P Int Int

add :: Int -> Int -> Int
add !a !b = a + b

firstOf :: P -> Int
firstOf (P !a _) = a

-- a bang on an argument it never uses
constOne :: Int -> Int
constOne !_ = 1

-- a bang under a lazy pattern, evaluated only with the lazy one
lazyBang :: (Int, Int) -> Int
lazyBang ~(!_, _) = 5

-- the first clause fails before the second's bang
choose :: Bool -> Int -> Int
choose True _ = 0
choose False !n = n

-- a bang where the first clause has already tested the value
again :: Maybe Int -> Int
again Nothing = 0
again !m = case m of { Just k -> k; Nothing -> -1 }

sumStrict :: [Int] -> Int
sumStrict = go 0
  where
    go !acc [] = acc
    go !acc (x : xs) = go (acc + x) xs

-- a strict binding of `where`, evaluated before the right-hand side
withWhere :: Int -> Int
withWhere n = m + 1
  where !m = n * 2

-- the operator `!`, defined and used with spaces and with none
(!) :: [a] -> Int -> a
xs ! n = xs !! n

main :: IO ()
main = do
  print (add 1 2)
  print (firstOf (P 3 undefined))
  print (lazyBang undefined)
  print (choose True undefined)
  print (choose False 4)
  print (again (Just 5), again Nothing)
  print (sumStrict [1 .. 100])
  print (withWhere 3)
  print ((\ !x -> x * 2) (21 :: Int))
  print (case Just (4 :: Int) of { Just !y -> y; Nothing -> 0 })
  let !z = 6 :: Int
  print z
  let !(a, _) = (7 :: Int, undefined :: Int)
  print a
  let !(Just u) = Just (13 :: Int)
      !w = u + 1
  print (u, w)
  r <- return (8 :: Int)
  !s <- return (r + 1)
  print s
  print [v | !v <- [10, 11 :: Int]]
  print ("abc" ! 1, "abc"!2, [True] ! 0)
  print (constOne undefined)
