-- RankNTypes: a `forall` in a function's result, its variables and its
-- context: instantiated where the function's application stands, and,
-- where the clauses have patterns past it, skolemised against them (GHC's
-- T1634, tc148, tc206 and T4284 are of this form); a nested context with
-- no `forall`, and a context after a `forall` after a context (tc236).
-- GHC 9.4.7 prints the same.
module Main (main) where

konst :: Int -> forall a. a -> a
konst _ = id

useK :: (forall a. a -> a) -> (Int, Bool)
useK f = (f 1, f True)

-- the result's forall, with a pattern after it in the clause
pairUp :: a -> (forall b. b -> (a, b))
pairUp x y = (x, y)

-- likewise with a context, and two clauses
shower :: Int -> (forall a. Show a => a -> String)
shower 0 x = show x
shower n x = replicate n '*' ++ show x

-- a forall after a context after a forall
weigh :: forall a. Num a => forall b. Ord b => a -> b -> b -> a
weigh x y z = if y > z then x + 1 else x

-- contexts in a row
weigh2 :: Num a => Ord b => a -> b -> b -> a
weigh2 x y z = if y > z then x * 2 else x

-- a combinator whose result is a polymorphic function (tc148's form)
class Twice x where
  twiceC :: x -> x

instance Twice Int where
  twiceC n = n * 2

instance Twice Bool where
  twiceC = not . not

combine :: (forall y. Twice y => y -> y) -> (forall x. Twice x => x -> x)
combine f = f . twiceC

main :: IO ()
main = do
  print (konst 1 'c')
  print (useK (konst 2))
  print (pairUp 'x' True, pairUp "s" (3 :: Int))
  putStrLn (shower 0 (Just 3))
  putStrLn (shower 2 "s")
  print (weigh (1 :: Int) 'b' 'a', weigh2 (5 :: Integer) "a" "b")
  print (combine twiceC (5 :: Int), combine id True)
