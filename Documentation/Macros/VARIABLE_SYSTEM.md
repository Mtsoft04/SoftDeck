# Variable system

String, integer and boolean values use the existing bounded configuration encoding. A variable retains its type after its first assignment. Each nested Macro has its own defaults. Parallel branches receive copies and discard changes when they join. The loop index is a reserved read-only integer scoped to the loop. General Action parameter substitution and secret references remain open.
