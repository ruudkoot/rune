module M where
g :: (forall a. a -> a) -> Int
g h = h 1
