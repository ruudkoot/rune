module M where
h :: Int -> Int
h = (+ 1)
g :: Int -> Int
g x = id $(h x)
