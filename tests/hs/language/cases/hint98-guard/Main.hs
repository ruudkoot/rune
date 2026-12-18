main :: IO ()
main = print (f (Just 1))
f :: Maybe Int -> Int
f m | Just x <- m = x
    | otherwise = 0
