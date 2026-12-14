# Running tests

<!-- Area: Testing -->

Running tests that are commands. A scheduler decides which jobs to start
and a supervisor runs them as children, ending one that ran too long or
wrote too much. The history records what earlier runs found, and the
command line says which tests to run. What a run cost, per suite and per
tag, and which of its tests break the limits on a test's CPU, are read
back from the events it wrote. The levels `milestone`, `campaign` and
`nightly` select the tests by rule, the first within a budget of CPU.
