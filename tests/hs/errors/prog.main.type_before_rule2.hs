-- rows: R160
-- Report 5 and 4.5.5 (R160): main's type IO t is taken before Rule 2's defaulting, as GHC takes it, so `main = 1`
-- wants an instance Num (IO t), which there is none of, and is refused there; Rule 2 first would default the
-- literal to Integer and refuse main for its type.
main = 1
