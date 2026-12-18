-- RecordWildCards: a record's `..` stands for the constructor's fields not
-- named before it. In a pattern each binds the variable of its name, in a
-- function's arguments, a `case`, a lambda, a `let` and a `do`'s binding;
-- in a construction each is the variable of its name that a local binds
-- (a parameter, a `let`, a `where`, a pattern's), and a field no local
-- binds is left out; a field named before the `..` keeps its own pattern
-- or value; a constructor of a type of several is matched by its own
-- fields alone. GHC 9.4.7 prints the same.
module Main (main) where

data Point = Point { x :: Int, y :: Int } deriving Show

data Shape = Circle { centre :: Point, radius :: Int }
           | Rect { corner :: Point, width :: Int, height :: Int }
  deriving Show

norm1 :: Point -> Int
norm1 Point {..} = abs x + abs y

swap :: Point -> Point
swap p = case p of
  Point {x = a, ..} -> let x = y in Point {y = a, ..}

area :: Shape -> Int
area Circle {..} = 3 * radius * radius
area Rect {..} = width * height

shift :: Int -> Shape -> Shape
shift d s = case s of
  Circle {centre = Point {..}, ..} -> Circle {centre = Point {x = x + d, ..}, ..}
  Rect {..} -> let corner' = corner in Rect {corner = corner' {x = d}, ..}

make :: Int -> Int -> Point
make x y = Point {..}

origin :: Point
origin = Point {..}
  where x = 0
        y = 0

partial :: Int -> Point
partial x = Point {y = 7, ..}

main :: IO ()
main = do
  let p = Point {x = 3, y = -4}
  print (norm1 p, swap p, make 1 2, origin, partial 5)
  print (map area [Circle (Point 0 0) 2, Rect (Point 1 1) 3 4])
  print (map (shift 10) [Circle (Point 1 2) 3, Rect (Point 1 1) 3 4])
  print ((\Point {..} -> x * y) p)
  Point {..} <- return (make 6 7)
  print (x + y)
  let Point {..} = make 8 9 in print (x, y)
