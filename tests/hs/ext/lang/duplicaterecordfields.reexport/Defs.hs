module Defs (Cat (..), Dog (Dog, other), Crate (..)) where

-- An exported type's field before a private one of its name, and after.
data Cat = Cat { tag :: String }
newtype Crate = Crate { tag :: Bool }
data Secret = Secret { tag :: Maybe String }
data Hidden = Hidden { other :: Maybe String }
data Dog = Dog { other :: String }
