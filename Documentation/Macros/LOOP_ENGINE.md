# Loop engine

Fixed repeats and bounded repeat-while steps share the plan’s deadline and budget. The builder allows up to 100 iterations per loop, and static expansion can impose a lower effective maximum. The loop index starts at zero. At exit the previous scope is restored.
