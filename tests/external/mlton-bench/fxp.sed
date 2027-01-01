# fxp asks with = whether a command succeeded, and the Basis Library's
# OS.Process.status is no equality type, though MLton's is: isSuccess is the
# library's own question, as in the port of examples/benchmarks/fxp
s/if status = OS\.Process\.success then/if OS.Process.isSuccess status then/
