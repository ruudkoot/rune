-- A let whose body is a case of its variable, which the alternatives name
-- again (core-let-case, from -O1): what the let is bound to is made in the
-- case, with no suspension, and is still the value the alternatives name; a
-- case that forces nothing leaves it unmade; and what it raises it raises
-- where the case would have. near's d, whose let the simplifier alone would
-- keep, is gone; nested's q, matched only after the let of what a match that
-- fails goes on to, is still one, and holds the names' numbers to these.
-- also: -O1
-- dump: lacks d#13
-- dump: has q#19
module Main where

data Result a = Answer a Int | Failure String

check :: Int -> Result Int
check n | n `mod` 3 == 0 = Failure ("no " ++ show n)
        | n > 1000 = error ("too big: " ++ show n)
        | otherwise = Answer (n * n) (n `mod` 7)

-- the result matched, and given back as it was
orElse :: Int -> Result Int -> Result Int
orElse n other =
  let r = check n
  in case r of
       Failure _ -> other
       Answer _ _ -> r

-- a list matched, and used again whole in one alternative alone
word :: String -> (String, String)
word s =
  let w = dropWhile (== ' ') s
  in case w of
       [] -> ("", "")
       _ -> span (/= ' ') w

wordsOf :: String -> [String]
wordsOf s = let p = word s in case p of
  ([], _) -> []
  (w, rest) -> if length w > 3 then fst p : wordsOf rest else wordsOf (snd p)

-- a literal matched, the variable in the default
near :: Int -> Int -> Int
near a b =
  let d = check' (a - b)
  in case d of
       0 -> 100
       1 -> 50
       _ -> if d > 10 then 0 else d

check' :: Int -> Int
check' d = if d < 0 then check' (negate d) else if even d then d `div` 2 else d

-- a pattern that forces nothing: r is not made
unmade :: Int -> Int
unmade n = let r = check (n + 2000) in case r of _ -> n + size [r]

size :: [a] -> Int
size = length

-- a let in the expression of another, each matched at once
nested :: Int -> Int
nested n =
  let r = let q = check n in case q of
            Answer v k | k > 3 -> Answer v (k + 1)
            _ -> q
  in case r of
       Answer v k -> v + k + weigh r
       Failure s -> length s + weigh r

weigh :: Result Int -> Int
weigh (Answer v _) = v `mod` 10
weigh (Failure s) = negate (length s)

total :: Result Int -> Int
total (Answer v k) = v + k
total (Failure _) = -1

main :: IO ()
main = do
  print (sum [ total (orElse n (orElse (n + 1) (Failure "none"))) | n <- [1 .. 300] ])
  print (wordsOf "  the quick brown   fox jumps over a lazy  dog ")
  print [ near a b | a <- [1 .. 4], b <- [2, 9, 30] ]
  print (sum [ near a b | a <- [1 .. 40], b <- [1 .. 40] ])
  print (map unmade [1, 2, 3])
  print (sum (map nested [1 .. 300]))
  print (map (total . (`orElse` Failure "")) [998, 999, 1000])
  print (total (orElse 1001 (Failure "")))
