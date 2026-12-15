-- ViewPatterns (GHC's view_patterns.rst): `(e -> p)` applies e to the
-- value and matches its result against p, in a function's arguments, a
-- lambda's, a case's alternatives, a statement's, a comprehension's, a
-- pattern binding's, and in a tuple's, a list's and a field's patterns
-- without parentheses of their own. The variables an argument before it
-- binds, or a pattern to its left, are in e's scope; e is applied only
-- where its result is matched; a view that fails falls to the next
-- clause. GHC 9.4.7 prints the same, with Data.Char for the Report's Char.
module Main (main) where

import Char (toUpper)

data Typ = Unit | Arrow Typ Typ

data View = VUnit | VArrow Typ Typ

view :: Typ -> View
view Unit = VUnit
view (Arrow a b) = VArrow a b

-- the docs' size, its view a function of the top level
size :: Typ -> Integer
size (view -> VUnit) = 1
size (view -> VArrow t1 t2) = size t1 + size t2

-- an argument's view naming the argument before it
clunky :: [(Int, Int)] -> Int -> Int -> Int
clunky env (flip lookup env -> Just v1) (flip lookup env -> Just v2) = v1 + v2
clunky _ a b = a + b

-- a view naming a variable to its left in one pattern
example :: Maybe ((String -> Integer, Integer), String) -> Bool
example (Just ((f, _), f -> 4)) = True
example _ = False

-- a view whose result is not matched is not applied
unused :: Int -> Int
unused (const (error "applied") -> _) = 7

-- nested views, a section's and a polymorphic function's
nested :: [Int] -> String
nested (map (* 2) -> (sum -> 12)) = "twelve"
nested (length -> 0) = "empty"
nested _ = "other"

-- an as-pattern, with a view inside
twice :: Int -> (Int, Int)
twice n@((+ 1) -> m) = (n, m)

data R = R {name :: String, age :: Int}

-- in a field's pattern, a tuple's and a list's, without parentheses
fields :: R -> String
fields R {name = map toUpper -> s, age = (> 17) -> True} = s
fields R {name = s} = s ++ "?"

pairs :: (Int, Int) -> Int
pairs (negate -> a, subtract 1 -> b) = a + b

elems :: [Int] -> [Int]
elems [abs -> x, abs -> y] = [x, y]
elems xs = xs

-- a class's method as the view
shown :: Show a => a -> Bool
shown (show -> "3") = True
shown _ = False

main :: IO ()
main = do
  print (size (Arrow Unit (Arrow Unit Unit)))
  print (clunky [(1, 10), (2, 20)] 1 2, clunky [(1, 10)] 1 2)
  print (example (Just ((fromIntegral . length, 0), "four")), example (Just ((fromIntegral . length, 0), "three")))
  print (unused 0)
  print (map nested [[1, 2, 3], [], [5]])
  print (twice 4)
  putStrLn (fields (R "ann" 30) ++ " " ++ fields (R "bob" 9))
  print (pairs (3, 4), elems [-1, -2], elems [1])
  print (shown (3 :: Int), shown "3")
  -- a lambda's, a case's, a statement's and a comprehension's
  print ((\(fst -> a) (snd -> b) -> a * b) (2, 0) (0, 3 :: Int))
  print (case "xyz" of { (reverse -> 'z' : _) -> "ends in z"; _ -> "not" })
  (words -> [w1, w2]) <- return "hello world"
  putStrLn (w2 ++ " " ++ w1)
  print [x | (subtract 1 -> x) <- [1, 2, 3 :: Int]]
  -- a pattern binding's, in a let and a where
  let (length -> n) = "four"
  print (n + local)
  where
    (succ -> local) = 9 :: Int
