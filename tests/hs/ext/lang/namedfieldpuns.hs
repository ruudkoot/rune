-- NamedFieldPuns: a field alone in a record's braces is the field and the
-- variable of its name: `C {f}` is `C {f = f}` in a pattern, a
-- construction and an update; a qualified field's pun binds the variable
-- of its unqualified name; a pun in a `let`'s pattern binding.
-- GHC 9.4.7 prints the same.
module Main (main) where

data Point = Point { x :: Int, y :: Int } deriving Show

norm1 :: Point -> Int
norm1 Point {x, y} = abs x + abs y

swap :: Point -> Point
swap Point {x = x0, y = y0} = let { x = y0; y = x0 } in Point {x, y}

moveX :: Int -> Point -> Point
moveX x p = p {x}

getX :: Point -> Int
getX Point {Main.x} = x

area :: Point -> Int
area p = let Point {x, y} = p in x * y

main :: IO ()
main = do
  let p = Point {x = 3, y = -4}
  print (norm1 p, swap p, moveX 10 p)
  print (getX p, area p)
  case p of
    Point {y} -> print y
