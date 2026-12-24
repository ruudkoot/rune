-- List comprehensions (Report 3.11) as Wadler's translation makes them (the
-- ir-and-optimization roadmap's M11): the list built onto a tail, each
-- generator a local recursive function over its list, a value its pattern
-- does not match going on with the rest of that list, then the outer one's.
module Main (main) where

pairs :: [(Int, Int)]
pairs = [(x, y) | x <- [1 .. 4], even x || x == 3, y <- [x .. 5], odd (x + y)]

-- a refutable pattern in an inner generator
justs :: [[Maybe Int]] -> [Int]
justs xss = [x + y | (Just x : rest) <- xss, Just y <- rest]

-- the element's type known only once the inner comprehension is made
nested :: Int -> Int
nested n = length [[(i, j) | j <- [i .. n]] | i <- [1 .. n], let k = i * i, k < 20]

triangles :: Int -> [(Int, Int, Int)]
triangles n = [(a, b, c) | c <- [1 .. n], b <- [1 .. c], a <- [1 .. b], a * a + b * b == c * c]

sevens :: Int
sevens = sum [x | x <- [1 .. 100], seventh x]
  where seventh x = x `mod` 7 == 0

main :: IO ()
main = do
  print pairs
  print (justs [[Just 1, Nothing, Just 2], [Nothing, Just 5], [Just 10], [Just 3, Just 4, Nothing, Just 5]])
  print (nested 6)
  print (triangles 20)
  print (take 5 [x * x | x <- [1 :: Int ..], x `mod` 3 /= 0])
  print (take 2 [x | x <- 1 : 2 : undefined :: [Int]])
  print (length [() | False])
  print [y | let y = 7 :: Int]
  print sevens
  print [z | (x, c) <- zip [1 :: Int ..] "abc", let z = x * 10, c /= 'b']
  print (concat [[a, b] | (a, b) <- [(1 :: Int, 2), (3, 4)], a < b, then' a])
  where then' a = a > 0
