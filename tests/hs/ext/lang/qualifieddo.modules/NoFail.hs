-- QualifiedDo's operations for Main over lists, with no `fail`: a block
-- whose patterns cannot fail never names it.
module NoFail ((>>=), (>>)) where

import Prelude hiding ((>>=), (>>))

(>>=) :: [a] -> (a -> [b]) -> [b]
xs >>= k = concatMap k xs

(>>) :: [a] -> [b] -> [b]
xs >> ys = xs >>= \_ -> ys
