-- A nest of recursive functions, each inside the one before: a list
-- comprehension is one, of a function for each generator, and so is the Read
-- that a record derives. core-strict looks for the fixed point of each group
-- in every round of the one around it, and has to go on from what it found
-- the round before: started again each time, a nest of N took 2^N readings,
-- and this program was hours in the compile at -O2.
-- dump: has Main.sums
module Main where

data Config = Config { name :: String, width :: Int, height :: Int, depth :: Int,
                       scale :: Double, visible :: Bool, tags :: [String], next :: Maybe Int }
  deriving (Eq, Ord, Show, Read)

-- 24 generators, one of them of more than one value in every eight
sums :: Int -> [Int]
sums n =
  [ a + b + c + d + e + f + g + h + i + j + k + l + m + o + p + q + r + s + t + u + v + w + x + y
  | a <- [1, n], b <- [a], c <- [b + 1], d <- [c], e <- [d], f <- [e], g <- [f], h <- [g], h > 1
  , i <- [1, h], j <- [i], k <- [j], l <- [k - 1], m <- [l], o <- [m], p <- [o], q <- [p]
  , r <- [q .. q + 1], s <- [r], t <- [s], u <- [t], even u || u > 2, v <- [u], w <- [v], x <- [w], y <- [x] ]

main :: IO ()
main = do
  print (sums 3)
  let c = Config { name = "a b", width = 3, height = -4, depth = 5, scale = 1.5, visible = True,
                   tags = ["x", "y"], next = Just 7 }
  print c
  print (read (show c) == c)
  print (length (reads "Config {name = \"a\", width = 1}" :: [(Config, String)]))
